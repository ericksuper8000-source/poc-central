# Vault + External Secrets Operator (PoC)

Guía de la integración del Objetivo 11. Vault corre en **modo dev** (sin persistencia ni TLS) y External Secrets Operator (ESO) sincroniza el Secret `poc-db` desde Vault hacia el namespace `poc`.

## Versiones usadas

- Vault chart `hashicorp/vault` **0.35.0** → Vault **2.2.2**
- ESO chart `external-secrets/external-secrets` **2.15.0** → ESO **v2.15.0**
- Chart `micro` **0.1.2** con bloque `externalSecrets`

## 1. Instalar Vault

```powershell
kubectl create namespace vault

# Token root aleatorio: se guarda en un Secret de Kubernetes, nunca en Git.
$TOKEN = [guid]::NewGuid().ToString('N')
kubectl -n vault create secret generic vault-dev-root-token `
  --from-literal=token=$TOKEN

helm repo add hashicorp https://helm.releases.hashicorp.com
helm repo update
helm install vault hashicorp/vault --namespace vault --version 0.35.0 `
  -f tools/vault/values.yaml `
  --set server.dev.devRootToken=$TOKEN `
  --wait --timeout 5m
```

## 2. Configurar Vault

El método `kubernetes` permite que ESO se autentique con el ServiceAccount `eso-vault` del namespace `poc`.

```powershell
$TOKEN = kubectl -n vault get secret vault-dev-root-token `
  -o jsonpath="{.data.token}" |
  ForEach-Object { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($_)) }

kubectl -n vault exec vault-0 -- env VAULT_TOKEN=$TOKEN `
  vault auth enable kubernetes

kubectl -n vault exec vault-0 -- env VAULT_TOKEN=$TOKEN `
  vault write auth/kubernetes/config `
  kubernetes_host="https://kubernetes.default.svc"

# Política de solo lectura para ESO.
@'
path "secret/data/global/postgres-poc" {
  capabilities = ["read"]
}
path "secret/metadata/global/postgres-poc" {
  capabilities = ["read", "list"]
}
'@ | kubectl -n vault exec -i vault-0 -- env VAULT_TOKEN=$TOKEN `
  vault policy write eso-poc -

kubectl -n vault exec vault-0 -- env VAULT_TOKEN=$TOKEN `
  vault write auth/kubernetes/role/eso-poc `
  bound_service_account_names=eso-vault `
  bound_service_account_namespaces=poc `
  audience=https://kubernetes.default.svc `
  policies=eso-poc ttl=1h
```

## 3. Guardar las credenciales de PostgreSQL en Vault

Se leen del Secret existente `poc-db` y se escriben en `secret/global/postgres-poc` sin imprimirlas:

```powershell
$u = kubectl -n poc get secret poc-db -o jsonpath="{.data.POSTGRES_USER}" |
  ForEach-Object { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($_)) }
$p = kubectl -n poc get secret poc-db -o jsonpath="{.data.POSTGRES_PASSWORD}" |
  ForEach-Object { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($_)) }
$d = kubectl -n poc get secret poc-db -o jsonpath="{.data.POSTGRES_DB}" |
  ForEach-Object { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($_)) }

$pf = Start-Process kubectl -ArgumentList @("-n","vault","port-forward","svc/vault","8200:8200") -PassThru
# Esperar a que el puerto responda; después:
$body = @{ data = @{ POSTGRES_USER=$u; POSTGRES_PASSWORD=$p; POSTGRES_DB=$d } } |
  ConvertTo-Json -Depth 5 -Compress
Invoke-RestMethod -Uri "http://127.0.0.1:8200/v1/secret/data/global/postgres-poc" `
  -Method Post -Headers @{ "X-Vault-Token" = $TOKEN } `
  -ContentType "application/json" -Body $body
Stop-Process -Id $pf.Id -Force
```

No copiar `$u`, `$p` ni `$d` a Git, documentos o chats.

## 4. Instalar ESO

```powershell
helm repo add external-secrets https://charts.external-secrets.io
helm repo update
helm install external-secrets external-secrets/external-secrets `
  --namespace external-secrets --create-namespace `
  --version 2.15.0 --set installCRDs=true `
  --wait --timeout 5m
```

## 5. Chart `micro`

El bloque `externalSecrets` del chart crea:

- ServiceAccount `eso-vault` en `poc`.
- `SecretStore/vault-poc` con auth Kubernetes contra Vault.
- `ExternalSecret/poc-db` que sincroniza `global/postgres-poc` hacia el Secret `poc-db`.

En `poc-backend-ops/cr/uat/1/values.yaml`:

```yaml
externalSecrets:
  enabled: true
  targetSecret: poc-db
  remoteKey: global/postgres-poc
```

El `ExternalSecret` usa `creationPolicy: Owner` y `deletionPolicy: Retain`: ESO es dueño del Secret mientras exista el `ExternalSecret`, pero conserva el Secret si se elimina el `ExternalSecret`.

## 6. Verificación

```powershell
kubectl -n poc get externalsecret,secretstore
kubectl -n poc get secret poc-db -o jsonpath="{.metadata.ownerReferences[0].kind}/{.metadata.ownerReferences[0].name}"
kubectl -n vault get pods,svc
curl.exe -s http://poc.local/api/info
git grep -i password
```

El Secret debe mostrar `SecretSynced=True` y `owner=ExternalSecret/poc-db`; `git grep` solo debe devolver nombres de claves o referencias a `secrets.*`, nunca valores reales.

## Notas de seguridad

- Vault dev es **efímero**: si el pod se reinicia, se pierden los datos de Vault. El Secret ya sincronizado permanece en Kubernetes, pero ESO no podrá refrescarlo hasta reconfigurar Vault.
- Vault dev no usa TLS; solo es aceptable dentro del cluster de la PoC.
- El token root está en el Secret `vault-dev-root-token` del namespace `vault`; no se escribe en Git ni en documentos.
- En producción: Vault con persistencia/TLS, auth Kubernetes con audiencias y políticas mínimas, y ESO con un `ClusterSecretStore` o `SecretStore` por equipo.
