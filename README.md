# poc-central

Repositorio central de la PoC: chart Helm compartido y, más adelante, las apps de ArgoCD.

```text
poc-central/
├── charts/micro/       # chart central para backend y frontend
├── tools/postgres/     # manifiestos de PostgreSQL (Application poc-tools)
└── appsets/            # AppProject y ApplicationSet (Objetivo 8)
```

## Chart `micro`

Un solo molde para todos los micros; cada uno aporta su `values.yaml` desde su repo `-ops`.

| Plantilla | Se genera... |
| --- | --- |
| `deployment.yaml` | Siempre. Sin `spec.replicas` si `hpa.enabled: true`. |
| `service.yaml` | Siempre, `ClusterIP` (el chart no permite `LoadBalancer`). |
| `ingress.yaml` | Solo si `ingress.enabled: true`. |
| `hpa.yaml` | Solo si `hpa.enabled: true`. |
| `pdb.yaml` | Solo si `pdb.enabled: true`. |

Reglas incluidas:

- `strategy` RollingUpdate con `maxUnavailable: 0` y `maxSurge: 1`.
- `startupProbe`, `readinessProbe` y `livenessProbe` con rutas configurables.
- `preStop` con `sleep` configurable para drenar conexiones.
- `securityContext` seguro por defecto (sin root, sin escalada, root FS de solo lectura).
- `POD_NAME`, `NODE_NAME` y `APP_VERSION` se inyectan siempre (APP_VERSION sale del tag de la imagen si no se define `appVersion`).

## Validar localmente

```bash
helm lint charts/micro

helm template poc-backend-uat1 charts/micro -n poc \
  -f ../poc-backend-ops/cr/uat/1/values.yaml

helm template poc-frontend-uat1 charts/micro -n poc \
  -f ../poc-frontend-ops/cr/uat/1/values.yaml

# Prueba del contrato: con HPA activo no debe aparecer "replicas:"
helm template poc-backend-uat1 charts/micro -n poc \
  -f ../poc-backend-ops/cr/uat/1/values.yaml --set hpa.enabled=true
```

## Repos relacionados

- `poc-backend` / `poc-frontend`: código e imágenes.
- `poc-backend-ops` / `poc-frontend-ops`: valores por país/ambiente/instancia.
