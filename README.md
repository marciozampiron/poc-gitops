# poc-gitops

Repositório GitOps da [POC de engenharia de plataforma](https://github.com/marciozampiron/cba-poc-jenkins)
(Backstage + Jenkins + Argo CD). Ele é a **fonte da verdade** do que roda em cada ambiente.

- A **esteira (Jenkins)** só builda e publica a imagem. Depois grava a nova versão em `dev` neste repo.
  Ela **não tem acesso ao cluster**.
- O **Argo CD** observa este repo e aplica. Com `selfHeal`, qualquer mudança feita à mão no cluster é desfeita.
- **Promover, voltar versão e escalar** são PRs neste repo. O merge é a aprovação, e o histórico do Git é a auditoria.

## Estrutura

```
apps/<system>/envs/<env>/<component>/
  kustomization.yaml          # configuração do ambiente: réplicas, host do Ingress
  version/kustomization.yaml  # a versão: imagem + k8s/base do MESMO commit do repo da app
```

| Ambiente | Namespace     | URL (com `make port-forward` na POC) |
|----------|---------------|---------------------------------------|
| dev      | `vitrine-dev` | http://vitrine-dev.localhost:8088     |
| qa       | `vitrine-qa`  | http://vitrine-qa.localhost:8088      |
| prd      | `vitrine-prd` | http://vitrine.localhost:8088         |

Cada `<system>/<env>/<component>` vira uma Application no Argo CD, por exemplo `vitrine-bff-qa`.
Quem cria as Applications é o ApplicationSet `golden-path`, que fica no repo da plataforma
(`kubernetes/argocd/golden-path.yaml`). Por isso basta criar uma pasta aqui para nascer uma Application.

A pasta `version/` aponta os manifestos para `?ref=<commit>` e a imagem para a tag desse mesmo commit.
Assim, **uma versão é um SHA**: código, imagem e manifesto andam juntos entre os ambientes.

## Fluxo

```
merge na main do repo da app
  → Jenkins: scan, testes, imagem :<sha>, push
  → Jenkins: commit em apps/<system>/envs/dev/<component>/version/   (automático)
  → Argo CD sincroniza dev

make promote SYSTEM=vitrine FROM=dev TO=qa   → PR (copia version/ de dev para qa) → merge → Argo CD sincroniza qa
make promote SYSTEM=vitrine FROM=qa  TO=prd  → PR + checklist                      → merge → Argo CD sincroniza prd
```

- **Guardrails da promoção:** só é permitido `dev → qa` e `qa → prd`. O PR já traz o link de *diff* entre a versão atual e a nova.
- **Rollback:** `git revert` do commit da promoção, também via PR.
- **Escala:** PR alterando `replicas` no `kustomization.yaml` do ambiente.
- **Validação:** todo PR roda `make validate` no GitHub Actions, que renderiza cada pasta como o Argo CD faria.

## Limites da POC

- **Aprovação:** um único usuário não consegue aprovar o próprio PR no GitHub, então aqui a "aprovação" é o merge.
  Num ambiente real, `envs/prd/` exige aprovação de um grupo de produção (CODEOWNERS e regras de aprovação de MR/PR).
- **Ambientes:** os três ambientes são namespaces do mesmo Minikube. Em produção cada ambiente tende a ser um
  cluster: o ApplicationSet ganha o gerador de clusters, e a imagem é copiada por digest entre registries, sem rebuild.

Este repositório não contém segredos.
