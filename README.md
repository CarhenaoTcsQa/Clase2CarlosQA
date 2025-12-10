# Pruebas Bureau - API Local

Resumen de cambios realizados

- Se creó un script PowerShell para ejecutar 15 casos de prueba sobre el endpoint `POST /api/bureau/consultar`.
- Se generó un CSV con los resultados de la ejecución local: `tests/bureau_test_results.csv`.
- Se leyó la documentación OpenAPI disponible en `/docs` y se ajustaron los payloads al schema (BureauRequest requiere `cliente_id` entero).

Archivos añadidos

- `tests/run_bureau_tests.ps1` : Runner en PowerShell que ejecuta los 15 escenarios definidos.
- `tests/bureau_test_results.csv` : Resultados exportados por el runner (se sobrescribe en cada ejecución).

Descripción de los 15 casos de prueba

Los escenarios cubren: path feliz (cliente con buen historial), cliente con deudas activas, cliente en lista de riesgo (CIFIN), validaciones de entrada (documento inválido, campo faltante), manejo de errores (servicio caído 503, timeout 5s, respuesta inválida), edge cases (documento duplicado, cliente extranjero, sin historial), rate limit 429, autenticación 401.

Cómo ejecutar las pruebas localmente

1. Abrir PowerShell en Windows.
2. Desde la raíz del proyecto ejecutar:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "c:\Users\2490109\Clase2CarlosQA\Clase2CarlosQA\tests\run_bureau_tests.ps1"
```

3. Al finalizar se crea/actualiza `tests/bureau_test_results.csv` con columnas: `id,scenario,expected,status,pass,detail`.

Notas sobre integración y esquema

- La documentación OpenAPI está disponible en `http://localhost:8000/docs` y el `openapi.json` en `http://localhost:8000/openapi.json`.
- El endpoint probado es `POST /api/bureau/consultar` y, según el OpenAPI del servicio, espera un body con `cliente_id` (integer) y responde con el schema `BureauResponse`.

Recomendaciones / próximos pasos

- Si quieres validar el "path feliz" o casos positivos, necesito IDs que existan en la base de datos mock del servicio (por ejemplo `cliente_id=123` aparece como ejemplo en el `BureauResponse`). Puedo actualizar los `cliente_id` en `tests/run_bureau_tests.ps1` y re-ejecutar.
- Puedo generar una colección Postman/Insomnia con los 15 casos para integración en CI o uso manual.
- Si el servicio depende de upstream (Bureau externo) y quieres simular respuestas (503, 429, malformados), conviene disponer de un mock o ajustar el servidor para simular esos códigos.

Contacto

Si quieres que haga cualquiera de los próximos pasos (ajustar IDs, crear colección Postman, simular errores), indícamelo y lo implemento.

---
Generado automáticamente por el script de pruebas — Fecha: 2025-12-10

## Pruebas de Transferencias

Se añadieron artefactos para automatizar 15 casos de prueba de transferencias (escenarios funcionales, límites, seguridad y edge-cases).

Archivos añadidos (carpeta `tests/`):

- `tests/transfer_cases.csv` : CSV con la tabla de los 15 casos (ID, Escenario, Pre-condiciones, Pasos, Validaciones, Resultado Esperado, Datos Prueba).
- `tests/postman_transfers_collection.json` : Colección Postman para importar y ejecutar los 15 casos de transferencias.
- `tests/run_transfer_tests.ps1` : Runner PowerShell que automatiza los 15 escenarios, incluyendo:
	- Concurrencia (caso 11) usando `Start-Job`.
	- Simulación de alta frecuencia / rate-limit (caso 14) ejecutando 12 requests rápidas.
	- Exporta resultados a `tests/transfer_test_results.csv`.

Cómo ejecutar los tests de transferencias:

1. Importar colección en Postman (opcional):

	 - Postman -> Import -> seleccionar `tests/postman_transfers_collection.json`.
	 - Crear/seleccionar Environment con `baseUrl = http://localhost:8000`.

2. Ejecutar runner PowerShell (automatizado):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "c:\Users\2490109\Clase2CarlosQA\Clase2CarlosQA\tests\run_transfer_tests.ps1"
```

3. Resultados:

- `tests/transfer_test_results.csv` se generará con un resumen de cada caso.

Notas importantes:

- Revisé `http://localhost:8000/openapi.json` — actualmente NO hay un endpoint de transferencias definido en el OpenAPI (`/api/transferencias/...` no aparece). Por eso los tests automáticos contra `/api/transferencias/transferir` pueden devolver 404 en tu servidor actual.
- Para ejecutar y validar todos los escenarios (503, OTP, compensaciones, rate-limit) de forma reproducible, recomiendo levantar un mock controlado que exponga `/api/transferencias/transferir`. Puedo generar ese mock (opción FastAPI) en este repo si quieres; con él ejecutaré los scripts y te entregaré resultados completos.

Si quieres que empuje el mock y ejecute los tests contra él, dime y procedo.
