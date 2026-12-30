"""配布する zip を作って確かめる。 使い方: python -I package.py
本体に data の段階を書き出させて (--dump-data)、参照されている画像だけを入れる。作った zip だけで地図を作れることも見る。
--no-game はゲームを使わず mod/ をそのまま固める (GitHub Actions 用。mod/ には使っている画像だけを置く)。"""
import json, os, re, shutil, subprocess, sys, tempfile, zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EXE = r"C:\Program Files (x86)\Steam\steamapps\common\Factorio\bin\x64\factorio.exe"
MODS = [os.path.join(ROOT, "mod")]


ALLOWED = re.compile(r"(info\.json|thumbnail\.png|changelog\.txt|LICENSE|README\.md|[a-z-]+\.lua|graphics/.+\.png|locale/[^/]+/[^/]+\.cfg|simulations/[^/]+\.lua)")


def info(mod):
    return json.load(open(os.path.join(mod, "info.json"), encoding="utf-8"))
BASE = ["base", "elevated-rails", "quality", "recycler", "space-age"]


def factorio(work, mods, *args):
    config = os.path.join(work, "config.ini")
    open(config, "w").write("[path]\nread-data=__PATH__executable__/../../data\nwrite-data=%s\n" % os.path.join(work, "write").replace("\\", "/"))
    names = BASE + [info(m)["name"] for m in MODS]
    json.dump({"mods": [{"name": n, "enabled": True} for n in names]}, open(os.path.join(mods, "mod-list.json"), "w"))
    done = subprocess.run([EXE, "--config", config, "--mod-directory", mods, *args], capture_output=True, text=True, errors="replace")
    if done.returncode or " Error " in done.stdout:
        sys.exit(done.stdout[-3000:])
    return done.stdout


def pack(mod, dist, skip):
    """mod を 名前_版.zip にする。skip(rel) が真の物は入れない。"""
    name, version = info(mod)["name"], info(mod)["version"]
    files = []
    for root, _, names in os.walk(mod):
        for f in names:
            rel = os.path.relpath(os.path.join(root, f), mod).replace("\\", "/")
            # 入れてよい物だけを入れる。覚えのないファイルがあれば止める。
            if rel == ".gitignore" or skip(rel):
                continue
            if not ALLOWED.fullmatch(rel):
                sys.exit("%s: 配布物に入れる予定のないファイルがあります: %s" % (name, rel))
            files.append(rel)
    os.makedirs(dist, exist_ok=True)
    target = os.path.join(dist, "%s_%s.zip" % (name, version))
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as z:
        for rel in sorted(files):
            z.write(os.path.join(mod, rel), "%s_%s/%s" % (name, version, rel))
    return target, files


def main():
    dist = os.path.join(ROOT, "dist")
    if "--no-game" in sys.argv[1:]:
        for m in MODS:
            target, files = pack(m, dist, lambda rel: False)
            print("%s: %d ファイル、%.1f MB" % (os.path.basename(target), len(files), os.path.getsize(target) / 1e6))
        return
    if "factorio.exe" in subprocess.run(["tasklist"], capture_output=True, text=True, errors="replace").stdout.lower():
        sys.exit("Factorio が起動中です。")
    with tempfile.TemporaryDirectory() as work:
        source = os.path.join(work, "source")
        for m in MODS:
            shutil.copytree(m, os.path.join(source, info(m)["name"]))
        factorio(work, source, "--dump-data")
        dump = open(os.path.join(work, "write", "script-output", "data-raw-dump.json"), encoding="utf-8").read()
        built = os.path.join(work, "built")
        os.makedirs(built)
        for m in MODS:
            name, version = info(m)["name"], info(m)["version"]
            used = set(re.findall(r"__%s__/(graphics/[^\"]+)" % name, dump))
            missing = [p for p in used if not os.path.isfile(os.path.join(m, p))]
            if not used or missing:
                sys.exit("%s: 画像の参照がおかしい %s" % (name, missing[:5]))
            target, files = pack(m, dist, lambda rel: rel.startswith("graphics/") and rel not in used)
            shutil.copy(target, built)
            print("%s: %d ファイル (画像 %d)、%.1f MB%s" % (os.path.basename(target), len(files), len(used), os.path.getsize(target) / 1e6,
                  "" if "thumbnail.png" in files else "、サムネイルなし"))
        save = os.path.join(work, "map.zip")
        factorio(work, built, "--create", save)
        factorio(work, built, "--benchmark", save, "--benchmark-ticks", "600", "--disable-audio")
        print("zip だけで地図を作り、600 tick 動きました。")


main()
