"""Exercise the real menu in an isolated profile, from source or with an exported PCK."""
import argparse
from hashlib import sha256
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

GAME = Path(__file__).resolve().parents[2]
PROFILE = "Godot/app_userdata/冒牌炼金术士 · 雾痕追踪 V0.2.10"
FIXTURE = (b"[profile]\nschema_version=1\nworkshop_seed=73625\n\n[material_inventory]\nlegacy_marker=36\n"
           b"[quality_skills]\nversion=1\nstock={}\nloadout=[]\n")


def check_archive(path, source):
    wrapper = json.loads(path.read_text("utf8"))
    payload = wrapper["payload"]
    if sha256(payload.encode("utf8")).hexdigest() != wrapper["checksum"]:
        return False
    catalog = json.loads(payload)
    if set(catalog) != {"version", "entries", "slots"} or catalog["version"] != 1:
        return False
    ids = []
    for item in catalog["entries"]:
        if set(item) != {"source", "spec", "id"} or len(item["spec"]) != 22 or item["source"] != source:
            return False
        ids.append(item["id"])
    return 2 <= len(ids) <= 3 and len(ids) == len(set(ids)) and sorted(ids) == sorted(catalog["slots"])


def run(args):
    output = args.out.resolve()
    if output.is_relative_to(GAME) or (output.exists() and not args.reload):
        raise SystemExit("请指定工程外尚不存在的隔离输出目录。重读上次的存档需加 --reload。")
    if args.reload and (args.ollama or args.wav or args.confirm_local):
        raise SystemExit("重开路线不接受模型或录音参数。")
    if bool(args.ollama) != args.confirm_local or (args.wav and (not args.confirm_local or not args.wav.is_file())):
        raise SystemExit("真实推理仅限已明确指定的本机模型，需 --ollama 模型名 --confirm-local。WAV 也会发往该服务。")
    engine = shutil.which(args.godot)
    if not engine:
        raise SystemExit("请指定 Godot 4.7.2 Standard 编辑器。")
    data = output / "data"
    user = data / PROFILE
    old = user / "progress.cfg"
    catalog = user / "ai_alchemy_v1.json"
    source_flag = output / "qa_source.txt"
    if args.reload:
        source = source_flag.read_text("ascii").strip()
        if source not in ("ollama", "practice") or old.read_bytes() != FIXTURE or not check_archive(catalog, source):
            raise SystemExit("未找到上次测试的原始夹具和有效收藏。")
    else:
        source = "ollama" if args.ollama else "practice"
        user.mkdir(parents=True)
        old.write_bytes(FIXTURE)
        source_flag.write_text(source, "ascii")
    for name in ("cache", "config", "shots"):
        (output / name).mkdir(exist_ok=True)
    env = dict(os.environ, APPDATA=str(data), LOCALAPPDATA=str(data), XDG_DATA_HOME=str(data),
               XDG_CACHE_HOME=str(output / "cache"), XDG_CONFIG_HOME=str(output / "config"),
               AI_UI_EVIDENCE=str(output / "shots"), AI_QA_USER_DIR=data.as_posix())
    cmd = [engine, "--audio-driver", "Dummy", "--resolution", "1280x720", "--max-fps", "32"]
    if args.gl:
        cmd += ["--rendering-method", "gl_compatibility"]
    cwd = GAME
    test = "res://tests/ai_alchemy/book_journey.gd"
    if args.pack:
        cwd = output
        test = str(output / "book_journey.gd")
        shutil.copyfile(GAME / "tests/ai_alchemy/book_journey.gd", test)
        cmd += ["--main-pack", str(args.pack.resolve(strict=True))]
    else:
        cmd += ["--path", str(GAME)]
    cmd += ["--script", test, "--", "--ai-qa-profile", "--ai-qa-level"]
    if args.classic:
        cmd += ["--classic-art"]
    if args.reload:
        cmd += ["--ai-qa-reload"]
    if args.ollama:
        cmd += ["--ai-qa-ollama=" + args.ollama, "--ai-qa-model-confirm"]
        if args.wav:
            cmd += ["--ai-qa-wav=" + str(args.wav.resolve())]
    log = output / ("restart.log" if args.reload else "journey.log")
    if log.exists():
        raise SystemExit("这条路线已有日志，请保留证据，重新选择隔离目录。")
    with log.open("xb") as f:
        result = subprocess.run(cmd, cwd=cwd, env=env, stdout=f, stderr=subprocess.STDOUT, timeout=1500)
    lines = log.read_text(encoding="utf8", errors="replace").splitlines()
    for line in lines:
        if line.startswith(("AI_UI_", "ERROR:", "SCRIPT ERROR:")):
            print(line[:550])
    passed = any("AI_UI_DONE " in line and "failures=0" in line and "save_unchanged=true" in line for line in lines)
    if result.returncode or not passed or any("SCRIPT ERROR:" in line or line.startswith("ERROR:") for line in lines):
        raise SystemExit(f"游戏路线未通过，详见 {log}")
    if old.read_bytes() != FIXTURE or not check_archive(catalog, source):
        raise SystemExit("原档内容、收藏结构或装备读回不符。")
    print("AI_QA_PASS", source, "reload=" + str(args.reload), "save_sha256=" + sha256(FIXTURE).hexdigest())


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--godot", default=os.environ.get("GODOT_BIN") or "godot")
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--pack", type=Path, help="用同版编辑器挂载已导出的 PCK")
    p.add_argument("--reload", action="store_true", help="只从上一次测试的隔离目录回读，不发出模型请求")
    p.add_argument("--classic", action="store_true")
    p.add_argument("--gl", action="store_true", help="OpenGL 兼容渲染")
    p.add_argument("--ollama", help="只允许玩家已授权的本机模型名")
    p.add_argument("--confirm-local", action="store_true", help="明确同意向本机 Ollama 发送测试咒语及所选 WAV")
    p.add_argument("--wav", type=Path, help="可选，有权用于测试的合成中文语音")
    try:
        run(p.parse_args())
    except (subprocess.TimeoutExpired, OSError, ValueError, KeyError) as exc:
        sys.exit(f"验证中断。{exc}")
