#!/usr/bin/env bash
set -euo pipefail
git config --global --add safe.directory /work
output="$PWD/mating-build"
package="$output/package"
{
  cat /etc/os-release
  mpicxx --version
  python3 --version
  scons --version
} > "$package/toolchain.txt" 2>&1
scons --Release --Disease=Malaria --jobs=4 > "$output/malaria-build.log" 2>&1
cp build/x64/Release/Eradication/Eradication "$package/Eradication"
strip "$package/Eradication"
"$package/Eradication" --get-schema --schema-path "$package/schema.json" > "$output/schema.log" 2>&1
ldd "$package/Eradication" > "$package/runtime-libraries.txt"
if grep -q 'not found' "$package/runtime-libraries.txt"; then
  cat "$package/runtime-libraries.txt"
  exit 1
fi
python3 - <<'PY'
import hashlib, json, os, subprocess
from pathlib import Path
package = Path('mating-build/package')
schema = json.loads((package / 'schema.json').read_text())
assert isinstance(schema, dict) and schema
metadata = {
    'repository': 'pselvaraj87/EMOD',
    'source_commit': subprocess.check_output(['git','rev-parse','HEAD'], text=True).strip(),
    'upstream_base': '01f8b6f20522ede55da11c208e24ef5c5207bb38',
    'build_image': os.environ['BUILD_IMAGE'],
    'build_command': 'scons --Release --Disease=Malaria --jobs=4',
    'platform': 'Linux x86_64',
    'fix': 'None: original round-based sampler; comparison baseline.',
    'validation': 'Unpatched comparison baseline; engine source matches upstream_base.',
    'sha256': {n: hashlib.sha256((package / n).read_bytes()).hexdigest()
               for n in ['Eradication', 'schema.json']},
}
(package / 'build-info.json').write_text(json.dumps(metadata, indent=2) + '\n')
PY
(cd "$package" && sha256sum Eradication schema.json build-info.json toolchain.txt runtime-libraries.txt > SHA256SUMS)
tar -czf "$output/emod-malaria-mating-baseline-linux-x64.tar.gz" -C "$package" .
