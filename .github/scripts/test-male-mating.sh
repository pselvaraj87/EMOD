#!/usr/bin/env bash
set -euo pipefail
git config --global --add safe.directory /work
output="$PWD/mating-build"
target=build/x64/Release/componentTests/componentTests

# Compile the original sampler with the new tests first. This edit exists only
# in this disposable CI checkout; restore it even if a build or test fails.
source_file=Eradication/VectorPopulation.cpp
cp "$source_file" "$output/VectorPopulation.fixed.cpp"
trap 'cp "$output/VectorPopulation.fixed.cpp" "$source_file"' EXIT
python3 - <<'PY'
from pathlib import Path
p = Path('Eradication/VectorPopulation.cpp')
fixed = '1u + m_context->GetRng()->uniformZeroToN32( m_UnmatedMaleTotal )'
old = 'uint32_t( round( m_context->GetRng()->e() * float(m_UnmatedMaleTotal) ) )'
s = p.read_text()
assert s.count(fixed) == 1
p.write_text(s.replace(fixed, old))
PY
scons --Release --jobs=4 "$target" > "$output/baseline-build.log" 2>&1
set +e
(cd componentTests && ../"$target" VectorPopulationMatingTest) > "$output/baseline-mating.log" 2>&1
baseline_status=$?
set -e
cat "$output/baseline-mating.log"
if [ "$baseline_status" -eq 0 ] || ! grep -q 'Failure in TestMaleMatingProportions' "$output/baseline-mating.log"; then
  echo 'Expected the original sampler to fail the mating proportions test.' >&2
  exit 1
fi
for suite in VectorPopulationTest VectorPopulationIndividualTest VectorCohortCollectionTest VectorFertilizerTest VectorGeneDriverTest VectorTraitModifiersTest; do
  (cd componentTests && ../"$target" "$suite") 2>&1 | tee "$output/baseline-$suite.log"
done
cp "$output/VectorPopulation.fixed.cpp" "$source_file"
trap - EXIT
scons --Release --jobs=4 "$target" > "$output/fixed-build.log" 2>&1
for suite in VectorPopulationMatingTest VectorPopulationTest VectorPopulationIndividualTest VectorCohortCollectionTest VectorFertilizerTest VectorGeneDriverTest VectorTraitModifiersTest; do
  (cd componentTests && ../"$target" "$suite") 2>&1 | tee "$output/$suite.log"
done
git diff --exit-code -- Eradication/VectorPopulation.cpp
