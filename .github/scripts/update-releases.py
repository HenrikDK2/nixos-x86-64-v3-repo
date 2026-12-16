"""Update the literal release pins owned by CI in GitHub binary recipes."""

import base64
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

from tree_sitter import Language, Parser, Query, QueryCursor
import tree_sitter_nix


NIX = Language(tree_sitter_nix.language())
PIN = Query(NIX, """
  ((binding attrpath: (attrpath) @name expression: (attrset_expression) @pin)
   (#eq? @name "release"))
""")
SYSTEM = "x86_64-linux"


def run(*args, cwd=None, env=None):
    return subprocess.check_output(args, cwd=cwd, env=env, text=True).strip()


def replace_pin(source, pin):
    tree = Parser(NIX).parse(source)
    matches = QueryCursor(PIN).captures(tree.root_node).get("pin", [])
    if tree.root_node.has_error or len(matches) != 1:
        raise ValueError("expected one literal release attribute set")
    node = matches[0]
    line_start = source.rfind(b"\n", 0, node.start_byte) + 1
    indent = re.match(rb"[ \t]*", source[line_start:]).group().decode()
    lines = ["{"]
    for key, value in pin.items():
        if not value.isprintable():
            raise ValueError(f"invalid characters in {key}")
        literal = json.dumps(value, ensure_ascii=False).replace("${", "\\${")
        lines.append(f"{indent}  {key} = {literal};")
    lines.append(indent + "}")
    return source[:node.start_byte] + "\n".join(lines).encode() + source[node.end_byte:]


def latest_pin(rule):
    headers = ["-H", "Accept: application/vnd.github+json"]
    if token := os.getenv("GH_TOKEN"):
        headers += ["-H", f"Authorization: Bearer {token}"]
    # Keep credentials out of exceptions and release asset requests.
    response = subprocess.run(
        ["curl", "-fsSL", "--retry", "3", "--max-time", "60", *headers,
         f"https://api.github.com/repos/{rule['repo']}/releases/latest"],
        stdout=subprocess.PIPE, text=True,
    )
    if response.returncode:
        raise ValueError(f"GitHub release request failed for {rule['repo']}")
    release = json.loads(response.stdout)
    tag = release["tag_name"]
    prefix, suffix = rule["tag"].split("{version}")
    match = re.fullmatch(re.escape(prefix) + "(.+)" + re.escape(suffix), tag)
    if not match:
        raise ValueError(f"release tag {tag!r} does not match {rule['tag']!r}")
    version = match[1]
    expected = rule["asset"].replace("{version}", version)
    assets = [a for a in release["assets"] if a["name"] == expected]
    if len(assets) != 1:
        raise ValueError(f"expected one asset named {expected!r} in {tag}, found {len(assets)}")
    asset = assets[0]
    digest = re.fullmatch(r"sha256:([0-9a-fA-F]{64})", asset.get("digest") or "")
    if digest:
        archive_hash = "sha256-" + base64.b64encode(bytes.fromhex(digest[1])).decode()
    else:
        archive_hash = json.loads(run("nix", "store", "prefetch-file", "--json",
                                      asset["browser_download_url"]))["hash"]
    return dict(version=version, hash=archive_hash)


def update(name, rule, source_root):
    pin = latest_pin(rule)
    old = rule["release"]
    if all(old.get(k) == v for k, v in pin.items()) and re.fullmatch(
        r"sha256-[A-Za-z0-9+/]{43}=", old.get("outHash", "")
    ):
        return None

    recipe = Path("pkgs", name, "default.nix")
    source = recipe.read_bytes()
    with tempfile.TemporaryDirectory() as tmp:
        # Evaluate an isolated copy of the exact flake CI is updating. A failed
        # download or postFetch must never leave a partially updated recipe.
        candidate = Path(tmp, "flake")
        shutil.copytree(source_root, candidate, symlinks=True, copy_function=shutil.copyfile)
        staged = candidate / recipe
        staged.parent.chmod(0o755)
        pin["outHash"] = ""
        staged.write_bytes(replace_pin(source, pin))

        # The archive is already hash-verified by fetchurl. Run the real fetchzip
        # locally as an ordinary derivation to measure the tree before pinning it.
        measure = """
          let f = builtins.getFlake (toString ./.);
              p = f.packages.x86_64-linux.${builtins.getEnv "RECIPE_NAME"};
          in p.overrideAttrs (_: { outputHash = null; outputHashAlgo = null; outputHashMode = null; })
        """
        tree = run("nix", "build", "--no-link", "--print-out-paths", "--impure", "--expr",
                   measure, cwd=candidate, env={**os.environ, "RECIPE_NAME": name})
        pin["outHash"] = run("nix", "hash", "path", tree)
        updated = replace_pin(source, pin)
        staged.write_bytes(updated)
        run("nix", "build", "--no-link", f".#packages.{SYSTEM}.{json.dumps(name)}", cwd=candidate)

        # Replace on the same filesystem, only after the fixed-output build passes.
        with tempfile.NamedTemporaryFile(dir=recipe.parent, delete=False) as handle:
            pending = Path(handle.name)
            try:
                handle.write(updated)
                handle.flush()
                shutil.copymode(recipe, pending)
                pending.replace(recipe)
            finally:
                pending.unlink(missing_ok=True)
    return f"{name} {old.get('version', 'new')} -> {pin['version']}"


def copy_tracked(dest):
    # `nix flake metadata` no longer copies the flake into the store (lazy
    # trees), so its `path` may not exist. Copy the files the flake sees:
    # tracked files as they are in the work tree, including the fresh flake.lock.
    files = run("git", "ls-files", "-z").split("\0")
    for name in filter(None, files):
        source = Path(name)
        if not source.exists() and not source.is_symlink():
            continue
        target = Path(dest, name)
        target.parent.mkdir(parents=True, exist_ok=True)
        if source.is_symlink():
            target.symlink_to(os.readlink(source))
        else:
            shutil.copy2(source, target)


def main():
    runner = Path(os.environ["RUNNER_TEMP"])
    updates, failures = [], []
    rules = json.loads(run("nix", "eval", "--json", f".#releaseUpdates.{SYSTEM}"))
    source_dir = tempfile.TemporaryDirectory()
    source_root = source_dir.name
    copy_tracked(source_root)
    for name, rule in rules.items():
        print(f"::group::Updating {name}", flush=True)
        try:
            if change := update(name, rule, source_root):
                updates.append(change)
        except (ValueError, KeyError, OSError, subprocess.CalledProcessError) as error:
            print(f"::error::{name}: {error}", file=sys.stderr)
            failures.append(name)
        finally:
            print("::endgroup::", flush=True)
    source_dir.cleanup()
    for filename, rows in [("updated.txt", updates), ("failed.txt", failures)]:
        (runner / filename).write_text("".join(row + "\n" for row in rows))
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as summary:
        print("### Package updates", *(updates or ["No package releases changed."]), sep="\n", file=summary)
        if failures:
            print("### Failed", *failures, sep="\n", file=summary)


if __name__ == "__main__":
    main()
