"""Index agent text by file and source position. Heuristics never trigger deletion."""
import argparse
from collections import Counter
import csv
from hashlib import sha256
import re
from pathlib import Path
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[2]
TEXT = set('.md .mdc .txt .rst .markdown .mdx .adoc .rules .prompt'.split())
BINARY = set('.doc .docx .xls .xlsx .ppt .pptx .pdf .odt'.split())
META = set('LICENSE LICENCE NOTICE COPYING AUTHORS README SKILL AGENTS .CURSORRULES'.split())
CODE = re.compile(r'^(?:[>*+\s-]*)(?:func |static func |var |def |class |enum |@export|const |[{}]|extends |godot |git |python[3 ]|res://)')
CHECK = re.compile(r'禁止|必须|不可|不允许|不得|强制|只允许|不能|验证|上限|下限|至少|至多|每次|均为|覆盖|自动|隔离|--migration-test|最低|最少|最多|[<>=≥≤]|\b(assert|require[ds]?|must|never|do not|only|always|avoid|ensure|validate|should|check|test|limit|exactly)\b',re.I)
FACT = re.compile(r'^(?:\d+\.? )?\x60?(?:res://|[.A-Za-z_/]+(?:\.gd|\.tscn)|[a-z_]+\()|(?:\d+\s*(?:个|级|次|份|种|项|%|帧|px|秒)|按键|快捷键|入口为|默认值|字段为|\.gd[:：#]\d+|返回值为|^版本号|^提交号|^SHA256|^https?://)')
def role(p):
    if re.search(r'(^|/)(NOTICE|LICENSE|LICENCE|COPYING|AUTHORS)(\.|$)',p,re.I):
        return '许可和归属'
    if p.startswith(('.codex_tmp/','04_Archive/','02_Prototype/AlchemyHD2D/','03_Build/')) or '/.godot/' in p or '/.venv/' in p:
        return '缓存或独立运行包'
    if p.startswith(('.cursor/', '.agents/')) or p=='AGENTS.md':
        return '自动上下文'
    if p.startswith(('04_工具与协作/项目检查/', '04_工具与协作/qq-codex-bridge/', '01_Skill/安装脚本/')):
        return '工程说明'
    if p.startswith('04_工具与协作/交付物/'):
        return '人用正文或交付物'
    if p.startswith('01_Skill/'):
        return '按需技能原件'
    if p.startswith(('memory/','04_工具与协作/','.workbuddy/')) or '验收' in p:
        return '历史证据'
    if p.startswith(('02_Prototype/','tools/', 'scripts/')):
        return '工程说明'
    return '人用正文或交付物'

def classify(s, fenced):
    if fenced or CODE.search(s):
        return 'R','代码或命令'
    if CHECK.search(s):
        return 'M','约束或可观察行为'
    if FACT.search(s):
        return 'R','参数或实现事实'
    return 'J','需上下文判断'

def included(p):
    return p.suffix.lower() in TEXT | BINARY or p.name.upper() in META or p.parts[0] in {'01_Skill','.agents','.cursor'}

def inventory(out, git, base):
    out.mkdir(parents=True,exist_ok=True)
    cmd=[git,'-c','safe.directory='+ROOT.as_posix(),'-c','core.quotepath=false','-c','core.safecrlf=false']
    def read(*args):
        return subprocess.check_output(cmd+list(args),cwd=ROOT)
    tracked={s for s in read('ls-tree','-r','--name-only','-z',base).decode().split('\0') if s}
    modified={p:read('show',base+':'+p) for p in read('diff','--name-only','-z',base).decode().split('\0')
              if p in tracked and included(Path(p))}
    files=set(modified)
    for top in ROOT.iterdir():
        if top.name=='.git' or top.is_symlink():
            continue
        for f in ([top] if top.is_file() else top.rglob('*')):
            p=f.relative_to(ROOT)
            if 'eval_1216' in p.parts or '.git' in p.parts or f.is_symlink():
                continue
            if included(p) and f.is_file():
                files.add(p.as_posix())
    counts=Counter()
    with (out/'files.csv').open('w',encoding='utf-8-sig',newline='') as fh, (out/'claims.csv').open('w',encoding='utf-8-sig',newline='') as ch:
        fw,cw=csv.writer(fh),csv.writer(ch)
        fw.writerow(['文件','字节','SHA256','范围','基线','重复R','可检验M','判断J','解析'])
        cw.writerow(['文件','行号','行内序号','候选类别','判别依据','原文SHA256','片段'])
        def index(path,data,scope,source):
            total=Counter()
            mode='附件或代码'
            if Path(path).suffix.lower() in TEXT or Path(path).name.upper() in META:
                mode='逐句初筛'
                fenced=False
                for i,line in enumerate(data.decode('utf-8-sig',errors='replace').splitlines(),1):
                    line=line.strip()
                    if line.startswith(('~~~',chr(96)*3)):
                        fenced=not fenced
                        continue
                    if len(line)<2 or re.fullmatch(r'[-= |#:*_]+',line):
                        continue
                    for j,s in enumerate([line] if fenced else re.split(r'(?<=[。；！？])|(?<=[.!?;]) +',line),1):
                        if not s.strip():
                            continue
                        cat,why=classify(s,fenced)
                        cw.writerow([path,i,j,cat,why,sha256(s.encode()).hexdigest(),"'"+s[:130]])
                        total[cat]+=1
                        counts[cat]+=1
                counts['text']+=1
            fw.writerow([path,len(data),sha256(data).hexdigest(),scope,source,total['R'],total['M'],total['J'],mode])
            counts['files']+=1
        for path in sorted(files):
            data=modified[path] if path in modified else (ROOT/path).read_bytes()
            index(path,data,role(path),'Git' if path in tracked else '磁盘')
            if path.startswith('01_Skill/') and path.endswith('.zip') and zipfile.is_zipfile(ROOT/path):
                with zipfile.ZipFile(ROOT/path) as z:
                    for part in z.infolist():
                        if not part.is_dir() and (Path(part.filename).suffix.lower() in TEXT or Path(part.filename).name.upper() in META):
                            index(path+'!/'+part.filename,z.read(part),'技能压缩包内页','压缩成员')
    print(dict(counts))
if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('out',type=Path)
    ap.add_argument('--git',default='git')
    ap.add_argument('--base',default='HEAD')
    args=ap.parse_args()
    inventory(args.out,args.git,args.base)
