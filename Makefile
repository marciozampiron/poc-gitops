.PHONY: promote validate
# Promocao por PR (dev -> qa, qa -> prd):
#   make promote SYSTEM=vitrine COMPONENT=bff FROM=dev TO=qa
#   make promote SYSTEM=vitrine FROM=qa TO=prd          # todos os componentes
COMPONENT ?= todos
promote:
	@test -n "$(SYSTEM)" -a -n "$(FROM)" -a -n "$(TO)" || { echo "informe SYSTEM, FROM e TO" >&2; exit 2; }
	./scripts/promote.sh $(SYSTEM) $(COMPONENT) $(FROM) $(TO)
# O mesmo que o Argo CD faz: renderiza cada <system>/<env>/<component>.
validate:
	@for d in apps/*/envs/*/*/; do kubectl kustomize "$$d" >/dev/null && echo "ok  $$d" || { echo "ERRO $$d" >&2; exit 1; }; done
