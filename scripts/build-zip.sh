#!/usr/bin/env bash
# Builds a reproducible dist/c3-platform.zip (+ dist/SHA256SUMS) for Devin Customize -> Plugins -> Upload .zip.
set -euo pipefail
export TZ=UTC LC_ALL=C
cd "$(dirname "$0")/.."
command -v jq >/dev/null || { echo "jq is required" >&2; exit 1; }
command -v zip >/dev/null || { echo "zip is required" >&2; exit 1; }
root=$PWD
# Devin drops a skill/rule whose frontmatter isn't valid YAML ("skillMalformed") without failing the upload.
python3 - <<'PY'
import glob, sys, yaml
bad = 0
for f in sorted(glob.glob('plugins/c3-platform/skills/*/SKILL.md') + glob.glob('plugins/c3-platform/rules/*.md')):
    t = open(f).read()
    try:
        fm = yaml.safe_load(t.split('---')[1]) if t.startswith('---') else None
        if not isinstance(fm, dict) or not fm.get('description'):
            raise ValueError('missing description')
    except Exception as e:
        print(f'bad frontmatter: {f}: {str(e).splitlines()[0]}', file=sys.stderr); bad = 1
sys.exit(bad)
PY
version=$(jq -r .version plugins/c3-platform/.devin-plugin/plugin.json)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp -R plugins/c3-platform/. "$tmp/"
find "$tmp" \( -name .git -o -name __MACOSX \) -prune -exec rm -rf {} +
find "$tmp" \( -name .DS_Store -o -name '*.swp' \) -delete
find "$tmp" -type d -exec chmod 755 {} +
find "$tmp" -type f -exec chmod 644 {} +
find "$tmp" -type f -name '*.sh' -exec chmod 755 {} +
find "$tmp" -exec touch -h -t 202001010000.00 {} +
mkdir -p dist
rm -f dist/c3-platform.zip
(cd "$tmp" && find .devin-plugin rules skills -type f | sort | zip -X -D -q "$root/dist/c3-platform.zip" -@)
(cd dist && { sha256sum c3-platform.zip 2>/dev/null || shasum -a 256 c3-platform.zip; } > SHA256SUMS)
echo "dist/c3-platform.zip $version"
cat dist/SHA256SUMS
