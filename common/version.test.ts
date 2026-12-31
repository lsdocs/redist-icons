import { expect, test } from "bun:test";
import { dynamicPythonVersion, npmVersion } from "./version.ts";

test("the npm version of a crate's version", () => {
  expect(npmVersion("7.3.1")).toBe("7.3.1");
  expect(npmVersion("7.3.2-post.1")).toBe("7.3.1");
  expect(npmVersion("7.4.48-post.12")).toBe("7.4.47");
  expect(npmVersion("7.3.2-rc.1")).toBe("7.3.2-rc.1");
});

test("a new npm version makes the Python version the crate's again", () => {
  const post =
    '[project]\nname = "x"\nversion = "7.3.1.post1"\ndynamic = ["description", "license"]\n\n[tool.y]\nversion = "1"\n';
  const plain =
    '[project]\nname = "x"\ndynamic = ["version", "description", "license"]\n\n[tool.y]\nversion = "1"\n';
  expect(dynamicPythonVersion(post)).toBe(plain);
  expect(dynamicPythonVersion(plain)).toBe(plain);
});
