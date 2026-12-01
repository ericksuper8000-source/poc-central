# poc-central

Repositorio central de la PoC DevSecOps sobre Kubernetes (AKS). Contiene el chart Helm compartido, la semilla de ArgoCD, las herramientas de plataforma y los controles de seguridad.

## Qué hace

- **`charts/micro`**: chart único para backend y frontend (Deployment, Service, Ingress, HPA, PDB, `ExternalSecret`, `SecretStore` y ServiceAccount de ESO).
- **`appsets/`**: AppProject `poc`, ApplicationSet `poc-uat1`, Application `poc-tools` (PostgreSQL) y Application `poc-security` (NetworkPolicies).
- **`tools/postgres`**: StatefulSet y Service de PostgreSQL con `securityContext` no-root.
- **`tools/security`**: 7 NetworkPolicies y guía de Pod Security.
- **`tools/vault`**: valores y guía de Vault + External Secrets Operator.
- **`.github/workflows/security.yml`**: gitleaks y Trivy config del chart.

## Estructura

```text
poc-central/
|-- charts/micro/          # chart Helm compartido + externalsecret.yaml
|-- appsets/
|   |-- project.yaml       # AppProject poc + rol readonly
|   |-- appset.yaml        # ApplicationSet poc-uat1
|   |-- tools.yaml         # Application poc-tools (PostgreSQL)
|   `-- security.yaml      # Application poc-security (NetworkPolicies)
|-- tools/
|   |-- postgres/          # StatefulSet/Service PostgreSQL
|   |-- security/          # NetworkPolicies + README
|   `-- vault/             # valores/guía Vault+ESO
`-- .github/workflows/security.yml
```

## Cómo se comunica con los demás repos

```text
poc-backend (código) ---tag---> GitHub Actions ---> ghcr.io/poc-backend
        |                                              |
        `--- actualiza ---> poc-backend-ops <----------'
                                  |
poc-frontend (código) --tag---> GitHub Actions ---> ghcr.io/poc-frontend
        |                                              |
        `--- actualiza ---> poc-frontend-ops <---------'

poc-central (chart + appsets + tools)
        |
        `--- ArgoCD lee el chart y los params/values de los repos -ops
                    |
                    |-- poc-backend-uat1  -> Deployment/Service backend
                    |-- poc-frontend-uat1 -> Deployment/Service/Ingress frontend
                    |-- poc-tools         -> PostgreSQL
                    `-- poc-security      -> NetworkPolicies
```

- El **ApplicationSet** usa generadores `git` que leen `cr/uat/1/params.yaml` de `poc-backend-ops` y `poc-frontend-ops`.
- Cada `params.yaml` incluye `opsRepo`; la Application usa **dos sources**: el chart de `poc-central` y los values de `$ops`.
- `poc-central` **no contiene código de aplicación ni construye imágenes**: solo el molde Helm y la configuración de ArgoCD.
- Los repos de código publican imágenes y actualizan su repo `-ops`; ArgoCD detecta ese commit y despliega.
- `poc-tools` administra PostgreSQL; `poc-security` administra las NetworkPolicies.
- Vault y ESO se instalan con Helm fuera de ArgoCD; la guía está en `tools/vault/README.md`.

## Aplicaciones en ArgoCD

| Application | Qué despliega | Revisión al cierre |
| --- | --- | --- |
| `poc-backend-uat1` | Backend desde chart + `poc-backend-ops` | `b0ff505 + 70219c7` |
| `poc-frontend-uat1` | Frontend desde chart + `poc-frontend-ops` | `b0ff505 + 0cf2332` |
| `poc-tools` | PostgreSQL de `tools/postgres` | `b0ff505` |
| `poc-security` | NetworkPolicies de `tools/security` | `b0ff505` |

Los commits de documentación pueden avanzar estas revisiones; no implican cambios de comportamiento.

## Chart `micro`

| Plantilla | Se genera... |
| --- | --- |
| `deployment.yaml` | Siempre. Incluye probes, `preStop`, `seccompProfile`; sin `spec.replicas` si HPA está activo. |
| `service.yaml` | Siempre, `ClusterIP`. |
| `ingress.yaml` | Solo si `ingress.enabled: true`. |
| `hpa.yaml` | Solo si `hpa.enabled: true`. |
| `pdb.yaml` | Solo si `pdb.enabled: true`. |
| `externalsecret.yaml` | Solo si `externalSecrets.enabled: true`: ServiceAccount, `SecretStore` y `ExternalSecret`. |

Reglas incluidas:

- RollingUpdate con `maxUnavailable: 0` y `maxSurge: 1`.
- `startupProbe`, `readinessProbe` y `livenessProbe` configurables.
- `preStop` con `sleep` configurable para drenar conexiones.
- `securityContext` no-root, sin escalada, `drop ALL` y `seccompProfile: RuntimeDefault`.
- `POD_NAME`, `NODE_NAME` y `APP_VERSION` inyectados; `APP_VERSION` sale de `appVersion` o del tag de la imagen.
- `probes.readinessEnabled` permite la prueba de caos; en producción debe quedar `true`.

## Validar localmente

```bash
helm lint charts/micro

helm template poc-backend-uat1 charts/micro -n poc \
  -f ../poc-backend-ops/cr/uat/1/values.yaml

helm template poc-frontend-uat1 charts/micro -n poc \
  -f ../poc-frontend-ops/cr/uat/1/values.yaml
```

## Seguridad

- gitleaks y Trivy config corren en `.github/workflows/security.yml`.
- Pod Security `restricted` en `poc`.
- Las 7 NetworkPolicies están declaradas, pero AKS tiene `networkPolicy: none`; no se aplican. Ver `tools/security/README.md`.
- No hay secretos en este repo: solo nombres de Secrets y referencias.

## Repos relacionados

- [`poc-backend`](https://github.com/ericksuper8000-source/poc-backend): código de la API.
- [`poc-frontend`](https://github.com/ericksuper8000-source/poc-frontend): código del frontend.
- [`poc-backend-ops`](https://github.com/ericksuper8000-source/poc-backend-ops): values del backend.
- [`poc-frontend-ops`](https://github.com/ericksuper8000-source/poc-frontend-ops): values del frontend.

## Estado

Al cierre de la PoC (1 dic 2026): **13/13 objetivos**, release 3 desplegada y cluster AKS pausado. La documentación completa de la PoC se mantiene en el paquete `K8s_Proyecto` (checklist, bitácora, estado y runbook de arranque).
