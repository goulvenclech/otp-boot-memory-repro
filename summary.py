"""Print a table from run.sh / run-extra.sh output: one row per boot, booted and trimmed RSS side by side."""
import re, sys
for path in sys.argv[1:]:
    rows = {}
    head = ""
    for line in open(path):
        if line.startswith("#"):
            head = line.strip()
        m = re.match(r"^(.*?) boot_s=(\S+) (booted|trimmed) (.*)$", line.strip())
        if not m:
            continue
        label, secs, tag, rest = m.groups()
        kv = dict(re.findall(r"(\w+)=([\d.]+)", rest))
        rows.setdefault((label, secs), {})[tag] = kv
    print(f"\n{path.split('/')[-1]}  {head}")
    print(f"{'boot':58} {'s':>4} {'rss':>7} {'peak':>7} {'vm':>6} {'code':>6} {'glibc_free':>10} {'after_trim':>10}")
    for (label, secs), d in rows.items():
        b, t = d.get("booted", {}), d.get("trimmed", {})
        print(f"{label:58} {secs:>4} {b.get('rss_mb','?'):>7} {b.get('peak_rss_mb','?'):>7} {b.get('vm_total_mb','?'):>6} {b.get('vm_code_mb','?'):>6} {b.get('glibc_free_mb','?'):>10} {t.get('rss_mb','?'):>10}")
