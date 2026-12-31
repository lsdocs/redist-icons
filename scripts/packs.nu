# The icon packs of this repository (crates/*): what each redistributes,
# and which of them a change or a release concerns.

# The repository root (this file's directory's parent).
const ROOT = path self ..

# Every pack: its directory under crates/, its crate name, the npm package
# it redistributes (crates/<dir>/package.json's other dependency than the
# bun workspace's `common`), and its generator task in the root
# package.json (`bun run gen:<task>`).
export def all-packs []: nothing -> table<dir: string, crate: string, npm: string, task: string> {
    let scripts = open ($ROOT | path join package.json) | get scripts
    # With `/` on Windows too: a glob reads `\` as an escape.
    glob ($ROOT | path join crates/*/Cargo.toml | str replace --all '\' '/')
    | sort
    | each {|manifest|
        let dir = $manifest | path dirname | path basename
        let npm = (
            open ($manifest | path dirname | path join package.json)
            | get dependencies
            | columns
            | where $it != common
            | first
        )
        let task = (
            $scripts
            | transpose name cmd
            | where {|s| $s.name starts-with "gen:" and ($s.cmd | str contains $"crates/($dir) ") }
            | first
            | get name
            | str replace "gen:" ""
        )
        {dir: $dir, crate: (open $manifest | get package.name), npm: $npm, task: $task}
    }
}

# The packs (directories under crates/) whose package.json HEAD changed
# since it branched off `base` (their merge base: changes made on `base`
# since then are not HEAD's), in the git repository of the current
# directory, sorted.
export def changed-packs [base: string]: nothing -> list<string> {
    ^git diff --name-only $"($base)...HEAD" -- "crates/*/package.json"
    | lines
    | where $it != ""
    | each { path split | get 1 }
    | uniq
    | sort
}

# The versions of `crate` on crates.io (its sparse index entry).
export def published-versions [crate: string]: nothing -> list<string> {
    let name = $crate | str lowercase
    let prefix = match ($name | str length) {
        1 => "1",
        2 => "2",
        3 => $"3/($name | str substring 0..0)",
        _ => $"($name | str substring 0..1)/($name | str substring 2..3)",
    }
    let response = http get --full --allow-errors --raw $"https://index.crates.io/($prefix)/($name)"
    if $response.status == 404 { return [] }
    if $response.status != 200 {
        error make --unspanned {msg: $"crates.io index: HTTP ($response.status) for ($crate)"}
    }
    $response.body | lines | where $it != "" | each { from json | get vers }
}

# The packs to release: those whose Cargo.toml version is neither on
# crates.io nor tagged `<crate>/v<version>` yet. A tagged version missing
# from crates.io is a failed publish (re-run tag.yml); a published version
# without a new-style tag was released before the migration.
export def unreleased-packs [
    --published: closure # crate -> its versions on crates.io (default: the sparse index)
    --tags: closure # -> the repository's tags (default: `git tag -l '*/v*'`)
]: nothing -> list<record<crate: string, version: string>> {
    # (`default` would call a closure given as the default value.)
    let published = if $published == null { {|crate| published-versions $crate } } else { $published }
    let tags = if $tags == null { ^git tag -l "*/v*" | lines } else { do $tags }
    all-packs
    | each {|p| {crate: $p.crate, version: (open ($ROOT | path join crates $p.dir Cargo.toml) | get package.version)} }
    | where {|p| $p.version not-in (do $published $p.crate) and $"($p.crate)/v($p.version)" not-in $tags }
}

# A post-release version's parts: `7.3.2-post.1` is the first one of npm's
# 7.3.1. Empty for any other version.
def post-parts [version: string]: nothing -> table<minor: string, patch: string, post: string> {
    $version | parse --regex '^(?<minor>\d+\.\d+)\.(?<patch>\d+)-post\.(?<post>\d+)$'
}

# The npm version that a crate's version stands for (common/version.ts has
# the same rule, for the generator).
export def npm-version [version: string]: nothing -> string {
    let parts = post-parts $version
    if ($parts | is-empty) { return $version }
    $"($parts.0.minor).(($parts.0.patch | into int) - 1)"
}

# The versions of the next release of a pack at `version` without a new npm
# version. Semver has no post-releases: the crate's is a pre-release of the
# next patch version, so that it is after npm's version and before its next
# one. Python has them, and would take the crate's for one of the next patch
# version: its version is its own.
export def next-post-release [version: string]: nothing -> record<cargo: string, python: string> {
    let parts = post-parts $version
    let post = if ($parts | is-empty) { 1 } else { ($parts.0.post | into int) + 1 }
    let npm = npm-version $version
    let next = $npm | split row "." | update 2 {|| ($in | into int) + 1 } | str join "."
    {cargo: $"($next)-post.($post)", python: $"($npm).post($post)"}
}

# Makes the pack in `dir` (its path) the next post-release: sets the
# versions in its Cargo.toml and pyproject.toml, and returns them.
export def set-post-release [dir: string]: nothing -> record<cargo: string, python: string> {
    let manifest = $dir | path join Cargo.toml
    let pyproject = $dir | path join pyproject.toml
    let next = next-post-release (open $manifest | get package.version)
    open --raw $manifest
    | str replace --regex '(?m)^version = "[^"]*"' $'version = "($next.cargo)"'
    | save --force $manifest
    let python = $'version = "($next.python)"'
    let text = open --raw $pyproject
    if ("version" in (open $pyproject | get project)) {
        $text | str replace --regex '(?m)^version = "[^"]*"' $python
    } else {
        $text | str replace --regex '(?m)^dynamic = \["version", ' $"($python)\ndynamic = ["
    }
    | save --force $pyproject
    $next
}

# The packs whose crate version (crates/<dir>/Cargo.toml, set by the
# generator) is not their npm package's (crates/<dir>/package.json) or a
# post-release of it: their sources were not regenerated after the npm
# package was updated.
export def stale-packs []: nothing -> list<record<dir: string, crate: string, npm: string>> {
    all-packs | each {|p|
        let base = $ROOT | path join crates $p.dir
        {
            dir: $p.dir
            crate: (open ($base | path join Cargo.toml) | get package.version)
            npm: (open ($base | path join package.json) | get dependencies | get $p.npm)
        }
    } | where {|p| (npm-version $p.crate) != $p.npm }
}
