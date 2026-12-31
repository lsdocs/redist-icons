/**
 * The npm version that a crate's version stands for.
 *
 * A pack released again without a new npm version (`nur post-release`) is
 * `7.3.2-post.1` for npm's 7.3.1: semver has no post-releases, and this is
 * after 7.3.1 and before npm's next version, whatever that is.
 * (scripts/packs.nu has the same rule, for the checks.)
 */
export function npmVersion(crateVersion: string): string {
  const post = /^(\d+\.\d+)\.(\d+)-post\.\d+$/.exec(crateVersion);
  return post ? `${post[1]}.${Number(post[2]) - 1}` : crateVersion;
}

/**
 * The text of a pyproject.toml with the crate's version as its own: without
 * the version that a post-release sets.
 */
export function dynamicPythonVersion(pyproject: string): string {
  return pyproject.replace(
    /^version = "[^"]*\.post\d+"\r?\ndynamic = \[/m,
    'dynamic = ["version", ',
  );
}
