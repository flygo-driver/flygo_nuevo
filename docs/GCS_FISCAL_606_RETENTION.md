# Retención 10 años — comprobantes gastos 606

## Rutas en Firebase Storage (GCS)

- **Adjuntos:** `fiscal_606/{AAAA}/{AAAAMM}_{RNC}_{NCF}.{ext}`
- **ZIP auditoría:** `admin_reports/{adminUid}/{timestamp}_606_{AAAAMM}.zip`

La app **no elimina** adjuntos al borrar un registro Firestore (conservación probatoria). El campo `retentionUntil` en `gastos_fiscales` documenta +10 años desde el alta.

## Lifecycle bucket (aplicar en GCP)

Configurar en el bucket de Firebase Storage (`flygo-rd.firebasestorage.app` o el default del proyecto):

```json
{
  "lifecycle": {
    "rule": [
      {
        "action": { "type": "Delete" },
        "condition": {
          "age": 3653,
          "matchesPrefix": ["fiscal_606/"]
        }
      }
    ]
  }
}
```

`3653` días ≈ 10 años. **No** configurar delete antes de 10 años en `fiscal_606/`.

Opcional: **Object Versioning** + **retention policy** (bucket lock) para inmutabilidad ante auditorías DGII.

## Comandos (operador con `gcloud`)

```bash
gcloud storage buckets update gs://BUCKET_ID --lifecycle-file=lifecycle-606.json
```

## Deploy asociado

- Reglas: `firebase deploy --only storage`
- Callables: `registrarGastoFiscal606`, `descargarAdjuntos606Zip`