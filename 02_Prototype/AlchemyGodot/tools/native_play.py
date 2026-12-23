"""Run the project's native Godot play test with a disposable save profile."""
import argparse
import datetime as dt
import html
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import uuid
import webbrowser

GAME = Path(__file__).resolve().parents[1]
DEFAULT = Path("D:/GameProject/Godot-4.7.2/Godot_v4.7.2-stable_win64_console.exe")


def save_report(out, data, errors, args):
    samples = data.get("samples", [])
    last = samples[-1] if samples else {}
    checks = data.get("checks", [])
    esc = html.escape
    summary = {
        "passed": not errors,
        "skill": args.skill, "laps": args.laps, "distance": args.distance,
        "mode": "watch" if args.watch else "headless",
        "game": data.get("game"), "engine": data.get("engine"),
        "passed_checks": sum(c["ok"] for c in checks), "checks": len(checks),
        "frames": len(samples), "casts": last.get("casts"), "hits": last.get("hits"),
        "damage": last.get("damage"), "issues": errors, "warnings": data.get("warnings", []), "report": str(out / "report.html"),
    }
    (out / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf8")
    title = "路线通过" if not errors else "路线未通过"
    body = f"""<!doctype html><html lang="zh"><meta charset="utf-8">
<title>冒牌炼金术士 · 原生试玩</title>
<style>body{{max-width:960px;margin:42px auto;padding:0 22px;background:#f6f7f3;color:#183635;font:16px/1.7 'Microsoft YaHei',sans-serif}}
h1{{margin:6px 0}}strong{{color:#086951}}aside,b{{color:#ab3619}}img{{width:100%}}section{{background:white;padding:20px}}a{{color:#19625f}}svg{{width:100%}}li{{padding:2px}}</style>
冒牌炼金术士　/　{esc(data.get('game','未知版本'))}　/　技能测试场　·　{'画面模式' if args.watch else '无界面'}
<h1>{title}　{summary['passed_checks']} / {len(checks)} 项</h1>
<aside>{'<br>'.join(esc(e) for e in errors)}</aside>
<p>菜单点击进入 → 测试场装入 {esc(args.skill)} → 往返 {args.laps} 轮 → 等待技能命中 → 返回菜单</p>
<p>Godot {esc(data.get('engine',''))}　·　{esc(out.name)}　·　<a href="engine.log">引擎日志</a>　<a href="summary.json">摘要</a></p>"""
    if samples:
        body += f"""<section><strong>{len(samples)} 个物理帧　　施法 {last['casts']} 次　　命中 {last['hits']} 次　　伤害 {last['damage']:.1f}　　剩余生命 {last['hp']:.1f}</strong>
<p>横向位置随物理帧的变化　·　橙点表示命中次数增加</p>"""
        low = min(s["x"] for s in samples)
        span = max(1, max(s["x"] for s in samples)-low)
        points, marks = [], []
        for i, s in enumerate(samples):
            x = 10 + 880*i/max(1,len(samples)-1)
            y = 120 - 106*(s["x"]-low)/span
            points.append(f"{x:.1f},{y:.1f}")
            if i and s["hits"] > samples[i-1]["hits"]:
                marks.append(f'<circle cx="{x}" cy="{y}" r="5" fill="#d27326"/>')
        body += f"""<svg viewBox="0 0 900 135"><polyline points="{' '.join(points)}" fill="none" stroke="#087763" stroke-width="3"/>{''.join(marks)}</svg>
<a href="result.json">逐帧数据和动作记录</a></section>"""
    body += "<h2>实际检查</h2><ol>"
    for c in checks:
        body += "<li>" + ("<strong>通过</strong>" if c["ok"] else "<b>失败</b>") + "　" + esc(c["name"]) + "</li>"
    body += "</ol><p>使用测试场接口设置初始技能与靶子，移动走游戏输入，施法、命中与伤害取自战斗系统。本次未验证战役进度、手感或性能。</p>"
    if summary["warnings"]:
        body += "<details><summary>引擎警告（详见日志）</summary>" + "<br>".join(map(esc, summary["warnings"])) + "</details>"
    for name in data.get("shots", []):
        body += f'<h3>{esc(name)}</h3><img src="{esc(name)}" loading="lazy">'
    (out / "report.html").write_text(body, encoding="utf8")
    print(json.dumps(summary, ensure_ascii=False), flush=True)
    if args.open:
        webbrowser.open((out / "report.html").as_uri())


def main():
    parser = argparse.ArgumentParser(description="冒牌炼金术士 · Godot 原生技能试玩")
    parser.add_argument("--watch", action="store_true", help="显示游戏画面并截图")
    parser.add_argument("--open", action="store_true", help="结束后打开本地报告")
    parser.add_argument("--skill", default="sk_soul_needle")
    parser.add_argument("--laps", type=int, default=4)
    parser.add_argument("--distance", type=int, default=96)
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN") or (str(DEFAULT) if DEFAULT.exists() else "godot"))
    args = parser.parse_args()
    if not (1 <= args.laps <= 20 and 30 <= args.distance <= 150):
        parser.error("往返次数 1 到 20，单程距离 30 到 150")
    engine = shutil.which(args.godot)
    if not engine:
        parser.error("没有找到 Godot 4.7.2。请用 --godot 指定路径。")
    base = next((Path(d+"/codexwork/alchemy-native") for d in ("G:", "D:") if Path(d+"/").is_dir()), GAME/"Evidence/native")
    out = base / (dt.datetime.now().strftime("%Y%m%d-%H%M%S-") + uuid.uuid4().hex[:8])
    profile = out / "profile"
    profile.mkdir(parents=True)
    (out / "running").touch()
    env = dict(os.environ, APPDATA=str(profile), LOCALAPPDATA=str(profile), XDG_DATA_HOME=str(profile),
               ALCHEMY_TEST_OUT=str(out), ALCHEMY_TEST_SKILL=args.skill,
               ALCHEMY_TEST_DISTANCE=str(args.distance), ALCHEMY_TEST_LAPS=str(args.laps))
    opts = ["--windowed","--resolution","1280x720","--audio-driver","Dummy"] if args.watch else ["--headless"]
    cmd = [engine,*opts,"--path",str(GAME),"--script","res://tests/native_play.gd","--","--migration-test"]
    errors, data = [], {}
    print(f"正在启动 Godot。报告目录 {out}", file=sys.stderr, flush=True)
    (out / "command.json").write_text(json.dumps(cmd,ensure_ascii=False),encoding="utf8")
    log = out / "engine.log"
    try:
        with log.open("wb") as f:
            proc = subprocess.run(cmd, cwd=GAME, env=env, stdout=f, stderr=subprocess.STDOUT, timeout=150)
        if proc.returncode:
            errors.append(f"引擎退出码 {proc.returncode}")
        lines = log.read_text(encoding="utf8", errors="replace").splitlines()
        data_warnings = [s[:320] for s in lines if s.startswith("WARNING:")]
        errors.extend([s[:320] for s in lines if "SCRIPT ERROR:" in s or s.startswith("ERROR:")][:4])
        if (out/"result.json").exists():
            data = json.loads((out/"result.json").read_text(encoding="utf8"))
            data["warnings"] = data_warnings
            if not data.get("passed") or not data.get("samples"):
                errors.append(data.get("failure") or "没有有效的逐帧记录")
        else:
            errors.append("缺少测试结果，请检查引擎日志与资源导入")
    except subprocess.TimeoutExpired:
        errors.append("150 秒超时，已结束本轮引擎进程")
    except (OSError, ValueError) as exc:
        errors.append(str(exc))
    finally:
        (out/"running").unlink(missing_ok=True)
    save_report(out, data, errors, args)
    return int(bool(errors))


if __name__ == "__main__":
    sys.exit(main())
