#!/usr/bin/env bash
# Promove uma versao entre ambientes abrindo um PR: copia a pasta version/ do
# componente de FROM para TO. O merge do PR e a aprovacao; o Argo CD aplica.
#
#   scripts/promote.sh <system> <component|todos> <from> <to>
#
# Guardrails: so dev -> qa e qa -> prd (nao pula ambiente); o componente
# precisa existir no ambiente de destino (a configuracao do ambiente — replicas,
# host — e criada uma vez, por PR proprio, nao pela promocao).
set -euo pipefail
[ $# -eq 4 ] || { echo "uso: $0 <system> <component|todos> <from> <to>" >&2; exit 2; }
system=$1 component=$2 from=$3 to=$4
case "$from>$to" in
  "dev>qa"|"qa>prd") ;;
  *) echo "promocao nao permitida: $from -> $to (so dev -> qa e qa -> prd)" >&2; exit 1 ;;
esac
cd "$(git rev-parse --show-toplevel)"
git fetch --quiet origin main

base="apps/$system/envs"
if [ "$component" = todos ]; then
  components=$(cd "$base/$from" && ls -d */ | tr -d /)
else
  components=$component
fi

ref_of() { sed -n 's#.*//k8s/base?ref=\([0-9a-f]*\).*#\1#p' "$1" | head -1; }
repo_of() { sed -n 's#^  - \(https://[^ ]*\)//k8s/base?ref=.*#\1#p' "$1" | head -1; }

branch="promote/$system-$to-$(date +%Y%m%d%H%M%S)"
git switch --quiet -c "$branch" origin/main
body="Promocao **$from -> $to** de \`$system\`."$'\n\n'"| Componente | $to hoje | Nova versao | Mudancas |"$'\n'"|---|---|---|---|"
changed=0
for c in $components; do
  src="$base/$from/$c/version/kustomization.yaml"
  dst="$base/$to/$c/version/kustomization.yaml"
  [ -f "$src" ] || { echo "nao existe: $src" >&2; exit 1; }
  [ -f "$base/$to/$c/kustomization.yaml" ] || { echo "$system/$c ainda nao tem configuracao em $to ($base/$to/$c/kustomization.yaml)" >&2; exit 1; }
  new=$(ref_of "$src"); old=$( [ -f "$dst" ] && ref_of "$dst" || echo "")
  [ "$new" != "$old" ] || { echo "$c: $to ja esta em ${new:0:12}"; continue; }
  cp "$src" "$dst"
  repo=$(repo_of "$src")
  body+=$'\n'"| $c | \`${old:0:12}\` | \`${new:0:12}\` | [diff]($repo/compare/$old...$new) |"
  changed=1
done
[ $changed -eq 1 ] || { git switch --quiet -; git branch -D --quiet "$branch"; echo "nada a promover"; exit 0; }

git add -A
git commit --quiet -m "$system: promove $from -> $to"
git push --quiet -u origin "$branch"
body+=$'\n\n'"Checklist de aprovacao:"$'\n'"- [ ] versao saudavel em \`$from\`"$'\n'"- [ ] testes/validacao de \`$from\` OK"
[ "$to" = prd ] && body+=$'\n'"- [ ] janela de mudanca / GMUD"
gh pr create --base main --head "$branch" --title "$system: promove $from -> $to" --body "$body"
git switch --quiet main 2>/dev/null || true
