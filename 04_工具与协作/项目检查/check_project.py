"""Check Git-tracked project inputs. No network, writes, extraction or game startup."""
import argparse
from hashlib import sha256
from io import BytesIO
from pathlib import Path, PurePosixPath
import posixpath
import re
import subprocess
import sys
import zipfile
from urllib.parse import unquote


ROOT = Path(__file__).resolve().parents[2]
MODULES = {"大纲", "文案", "关卡", "战斗", "系统", "数值"}
PLANS = {f"00_Doc/{module}/README.md" for module in MODULES} | {
    "00_Doc/README.md", "00_Doc/大纲/当前玩法与流程.md", "00_Doc/文案/NPC.md",
    "00_Doc/战斗/技能.md", "00_Doc/系统/道具.md", "00_Doc/系统/炼金工房.md", "00_Doc/系统/天赋系统.md",
}
DOC_VERSION = re.compile(
    r"^[ \t]*(?:"
    r"(?:\*\*)?(?:(?:版本|基于)[ \t:：]*|version:[ \t]*)?"
    r"|(?:#[ \t]+|<title>)(?:[^\r\n\[\]<>]*?[ \t])?"
    r")v[0-9]+(?:\.[0-9]+){1,3}(?=\s|\*\*|</title>|$)",
    re.IGNORECASE | re.MULTILINE,
)
DOC_LINK = re.compile(r"\]\(([^)#\n]+)(?:#[^)]*)?\)")
TESTS = "02_Prototype/AlchemyGodot/tests/"
CACHES = {".codex_tmp", ".godot", ".pytest_cache", "__pycache__", ".venv",
          "node_modules", "deriveddatacache", "intermediate"}
POINTER = re.compile(rb"version https://git-lfs.github.com/spec/v1\r?\n"
                     rb"oid sha256:([0-9a-f]{64})\r?\nsize [1-9][0-9]*\s*")
SAVE = re.compile(r"""["']user://(?:progress(?:\.workshop-demo)?|game_settings)\.cfg["']""")
ARGS = r"OS\.get_cmdline_user_args\(\)"
FLAG = r"""["']--migration-test["']"""


def unsafe_save_line(text):
    """Check direct player paths in test code, not temporary names or comments."""
    lines = [(n, s.split("#", 1)[0].rstrip().expandtabs(4))
             for n, s in enumerate(text.splitlines(), 1)]
    lines = [(n, len(s) - len(s.lstrip()), s.lstrip()) for n, s in lines if s.strip()]
    aliases = set()
    constants = set()
    guarded_at = None
    positive_at = None
    for i, (number, indent, code) in enumerate(lines):
        if re.match(r"(?:static\s+)?func\s", code):
            aliases.clear()
            guarded_at = positive_at = None
        if guarded_at is not None and indent < guarded_at:
            guarded_at = None
        if positive_at is not None and indent <= positive_at:
            positive_at = None
        key = re.fullmatch(rf"const\s+(\w+)\s*(?::\s*\w*)?\s*=\s*{SAVE.pattern}", code)
        if key:
            constants.add(key[1])
            continue
        alias = re.fullmatch(rf"(?:var\s+)?(\w+)\s*(?::\s*\w*)?\s*=\s*{ARGS}", code)
        if alias:
            aliases.add(alias[1])
        if guarded_at is None and positive_at is None:
            if SAVE.search(code) or any(re.search(rf"\b{key}\b", code) for key in constants):
                return number
        if not code.startswith("if "):
            continue
        args = "(?:" + "|".join([ARGS, *aliases]) + ")"
        missing = rf"(?:not\s+{args}\.has\({FLAG}\)|{FLAG}\s+not\s+in\s+{args}|not\s+{FLAG}\s+in\s+{args})"
        if re.fullmatch(rf"if\s+(?:{args}\.has\({FLAG}\)|{FLAG}\s+in\s+{args})\s*:", code):
            positive_at = indent
        if re.fullmatch(rf"if\s+{missing}(?:\s+or\s+.+)?\s*:", code):
            body = lines[i+1:]
            for _, level, child in body:
                if level <= indent or SAVE.search(child):
                    break
                if level == body[0][1] and re.fullmatch(r"return(?:\s+(?:false|null|\d+))?", child):
                    guarded_at = indent
                    break
    return None


def check_zip(stream, checksum, name, release):
    """Return 'pointer' or 'zip'. A pointer alone is never a verified release."""
    record = re.fullmatch(r"([0-9a-fA-F]{64})(?:[ \t]+\*?(.+))?", checksum.strip())
    if not record or record[2] not in (None, name):
        raise ValueError("SHA-256 文件格式或包名不匹配")
    expected = record[1].lower()
    head = stream.read(1024)
    if head.startswith(b"version "):
        pointer = POINTER.fullmatch(head)
        if not pointer or stream.read(1) or pointer[1].decode() != expected:
            raise ValueError("Git LFS 指针无效或 oid 与 SHA-256 不符")
        if release:
            raise ValueError("只有 Git LFS 指针，发布验包需要 ZIP 实体")
        return "pointer"
    digest = sha256(head)
    for chunk in iter(lambda: stream.read(1024 * 1024), b""):
        digest.update(chunk)
    if digest.hexdigest() != expected:
        raise ValueError("ZIP 的 SHA-256 不匹配")
    stream.seek(0)
    with zipfile.ZipFile(stream) as archive:
        if release:
            if not any(f.filename.lower().endswith(".exe") and f.file_size for f in archive.infolist()):
                raise ValueError("Windows 试玩包缺少可执行文件")
            corrupt = archive.testzip()
            if corrupt is not None:
                raise ValueError(f"ZIP 成员校验失败 {corrupt}")
    return "zip"


def check(tracked, changed, open_file, release=False):
    errors = []
    pointers = packages = 0
    docs = set()
    names = {PurePosixPath(p).name.casefold() for p in PLANS if not p.endswith('/README.md')}
    for path in sorted(tracked):
        parts = PurePosixPath(path).parts
        lower = path.casefold()
        if (CACHES.intersection(lower.split("/")[:-1]) or lower.endswith(".pyc")
                or lower.startswith(("02_prototype/alchemyhd2d/", "03_build/previews/"))):
            errors.append(f"{path} 禁止跟踪缓存、预览或旧 UE 工程")
        if parts[0] == "00_Doc":
            if path != "00_Doc/README.md" and (len(parts) < 3 or parts[1] not in MODULES):
                errors.append(f"{path} 请归入现行六个策划模块")
            elif path not in PLANS and parts[-1].casefold() in names:
                errors.append(f"{path} 重复的现行策划正文")
            if lower.endswith((".md", ".html")):
                docs.add(path)
    for path in sorted(PLANS - tracked):
        errors.append(f"{path} 现行策划正文未跟踪")
    tests = {p for p in changed & tracked if p.startswith(TESTS) and p.endswith(".gd")}
    for path in sorted(docs | tests):
        try:
            with open_file(path) as src:
                text = src.read().decode("utf-8-sig")
            if path in docs:
                if not DOC_VERSION.search(text[:512]):
                    errors.append(f"{path} 文首缺少有效版本号（如 V0.2 或 V0.2.11）")
                if path.endswith(".md"):
                    for href in DOC_LINK.findall(text):
                        if href.startswith(("https://", "http://", "mailto:")):
                            continue
                        target = posixpath.normpath(posixpath.join(posixpath.dirname(path), unquote(href)))
                        if target not in tracked:
                            errors.append(f"{path} 链接目标不存在 {target}")
            if path in tests and (line := unsafe_save_line(text)):
                errors.append(f"{path}:{line} 真实存档路径缺少 --migration-test 入口保护")
        except (OSError, UnicodeError) as exc:
            errors.append(f"{path} {exc}")
    zips = {p.removesuffix(".sha256") for p in tracked
            if re.fullmatch(r"03_Build/[^/]+\.zip(?:\.sha256)?", p)}
    if release and not zips:
        errors.append("03_Build 下没有已跟踪的 Windows 试玩包")
    for path in sorted(zips):
        sidecar = path + ".sha256"
        if not {path, sidecar} <= tracked:
            errors.append(f"{path} ZIP 与 .sha256 必须一同跟踪")
            continue
        try:
            with open_file(sidecar) as src:
                checksum = src.read().decode("utf-8-sig")
            with open_file(path) as src:
                kind = check_zip(src, checksum, PurePosixPath(path).name, release)
            pointers += kind == "pointer"
            packages += kind == "zip"
        except (OSError, RuntimeError, ValueError, zipfile.BadZipFile) as exc:
            errors.append(f"{path} {exc}")
    return errors, f"策划文档 {len(docs)}，受检测试 {len(tests)}，ZIP 实体 {packages}，仅 LFS 指针 {pointers}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--git", default="git", help="Git 可执行文件路径")
    parser.add_argument("--base", default="HEAD", help="比较基线提交，CI 请提供合并基线")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--staged", action="store_true", help="只检查 Git 暂存区")
    mode.add_argument("--release", action="store_true", help="要求本地 ZIP 实体并校验成员和 Windows 入口")
    args = parser.parse_args()

    def git(*cmd):
        return subprocess.check_output([args.git, "-c", "safe.directory=" + ROOT.as_posix(),
                                        *cmd], cwd=ROOT)

    def paths(*cmd):
        return set(git(*cmd).decode("utf-8").split("\0")) - {""}

    def open_file(path):
        if args.staged:
            return BytesIO(git("show", ":" + path))
        file = ROOT / path
        if not file.resolve().is_relative_to(ROOT):
            raise ValueError("文件路径超出仓库")
        return file.open("rb")

    try:
        base = git("rev-parse", "--verify", "--end-of-options", args.base + "^{commit}").decode().strip()
        tracked = paths("ls-files", "--cached", "-z")
        mode_args = ["--cached"] if args.staged else []
        changed = paths("diff", "--no-renames", "--name-only", "-z", *mode_args, base,
                        "--", TESTS)
        if not args.staged:
            # A working-tree move may replace both a linked script and its test.
            inputs = ("00_Doc", "05_Art", "ArtSource", "02_Prototype/AlchemyGodot")
            tracked -= paths("ls-files", "--deleted", "-z", "--", *inputs)
            additions = paths("ls-files", "--others", "--exclude-standard", "-z", "--", *inputs)
            tracked |= additions
            changed.update(p for p in additions if p.startswith(TESTS))
        errors, summary = check(tracked, changed, open_file, args.release)
    except (OSError, subprocess.CalledProcessError, ValueError) as exc:
        print(exc, file=sys.stderr)
        return 2
    for error in errors:
        print(error, file=sys.stderr)
    print("FAIL" if errors else "PASS", summary)
    return int(bool(errors))


if __name__ == "__main__":
    sys.exit(main())
