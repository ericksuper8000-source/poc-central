# NetworkPolicy de la PoC

Estas políticas implementan el modelo:

- Denegar todo por defecto en `poc`.
- Permitir DNS hacia `kube-system` (`kube-dns`).
- Permitir ingress controller → frontend:8080.
- Permitir frontend → backend:8080.
- Permitir backend → postgres:5432.

## Estado en este AKS

El cluster `aks-poc` usa Azure CNI con:

```text
networkPlugin: azure
networkPolicy: none
```

Por eso las políticas se pueden crear, pero **no se aplican**. La prueba con un pod `busybox` en `poc` confirmó que todavía puede abrir `postgres:5432`.

Para aplicarlas de verdad habría que habilitar un motor de NetworkPolicy, por ejemplo:

```powershell
az aks update -g rg-poc-k8s -n aks-poc --network-policy azure
```

Ese cambio puede provocar un rollout de nodos; no se ejecutó para no arriesgar la PoC. Antes de habilitarlo hay que validar que los probes del kubelet y el DNS sigan funcionando.

## Pod Security

El namespace `poc` queda con Pod Security Standards `restricted`:

```powershell
kubectl label namespace poc `
  pod-security.kubernetes.io/enforce=restricted `
  pod-security.kubernetes.io/audit=restricted `
  pod-security.kubernetes.io/warn=restricted `
  --overwrite
```

El chart `micro` y el StatefulSet de PostgreSQL declaran:

- `runAsNonRoot: true` y UID/GID no-root (1000/101/70).
- `allowPrivilegeEscalation: false`.
- `capabilities.drop: ["ALL"]`.
- `seccompProfile.type: RuntimeDefault`.

Prueba de admisión (debe fallar):

```powershell
kubectl -n poc run pss-test --image=nginx:alpine --restart=Never
```

Resultado esperado: `violates PodSecurity "restricted:latest"` por privilegios, capabilities, `runAsNonRoot` y `seccompProfile`.

## Verificación

```powershell
kubectl -n poc get networkpolicy
kubectl -n poc run nettest --image=busybox:1.36 --restart=Never --command -- `
  sh -c 'nc -zv -w 3 postgres 5432'
kubectl -n poc logs nettest
kubectl -n poc delete pod nettest
kubectl get ns poc --show-labels
```

Con `networkPolicy: none`, `nc` muestra `postgres ... open`. Con un motor habilitado, debe dar timeout. Las etiquetas de Pod Security sí se aplican y bloquean pods inseguros.
