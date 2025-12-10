param()

$baseUrl = 'http://localhost:8000'
$endpoint = "$baseUrl/api/bureau/consultar"

Write-Output "Base URL: $baseUrl"
Write-Output "Endpoint: $endpoint"

$cases = @(
    @{ id=1; scenario='Path feliz (cliente con buen historial)'; payload=@{ cliente_id=1001 }; expect=200; expectKeys=@('score','deudas_activas') ; priority='Alta' },
    @{ id=2; scenario='Cliente con deudas activas'; payload=@{ cliente_id=1002 }; expect=200; expectKeys=@('deudas_activas'); priority='Alta' },
    @{ id=3; scenario='Cliente en lista de riesgo CIFIN'; payload=@{ cliente_id=1003 }; expect=200; expectKeys=@('mensaje'); priority='Alta' },
    @{ id=4; scenario='Documento inválido (formato)'; payload=@{ cliente_id='ABC' }; expect=422; expectKeys=@(); priority='Alta' },
    @{ id=5; scenario='Documento faltante'; payload=@{}; expect=422; expectKeys=@(); priority='Alta' },
    @{ id=6; scenario='Servicio caído (503) - simular upstream'; payload=@{ cliente_id=1006 }; expect=@(502,503); expectKeys=@(); priority='Alta' },
    @{ id=7; scenario='Timeout 5s (respuesta tardía)'; payload=@{ cliente_id=1007 }; expect='timeout'; expectKeys=@(); priority='Alta'; timeout=5 },
    @{ id=8; scenario='Respuesta inválida / schema corrupted'; payload=@{ cliente_id=1008 }; expect=@(502,500); expectKeys=@(); priority='Alta' },
    @{ id=9; scenario='Documento duplicado (múltiples registros)'; payload=@{ cliente_id=1009 }; expect=200; expectKeys=@('records'); priority='Media/Alta' },
    @{ id=10; scenario='Cliente extranjero (pasaporte)'; payload=@{ cliente_id=1010 }; expect=@(200,204); expectKeys=@(); priority='Media' },
    @{ id=11; scenario='Sin historial (cliente nuevo)'; payload=@{ cliente_id=1011 }; expect=@(200,204); expectKeys=@('tiene_historial'); priority='Alta' },
    @{ id=12; scenario='Dato parcial (campos null)'; payload=@{ cliente_id=1012 }; expect=@(200,502,500); expectKeys=@(); priority='Media' },
    @{ id=13; scenario='Respuesta malformada (no JSON)'; payload=@{ cliente_id=1013 }; expect=@(502,500); expectKeys=@(); priority='Alta' },
    @{ id=14; scenario='Rate limiting / 429 desde bureau'; payload=@{ cliente_id=1014 }; expect=@(429,502); expectKeys=@(); priority='Media' },
    @{ id=15; scenario='Autenticación inválida/401 (API key missing)'; payload=@{ cliente_id=1015 }; expect=401; expectKeys=@(); priority='Alta'; headers=@{ 'API-Key' = 'INVALID' } }
)

$results = @()

function Try-Invoke {
    param(
        $uri,
        $body,
        $headers,
        $timeoutSec = 10
    )
    try {
        $json = $body | ConvertTo-Json -Depth 10
        $response = Invoke-WebRequest -Method Post -Uri $uri -Body $json -ContentType 'application/json' -TimeoutSec $timeoutSec -Headers $headers -UseBasicParsing -ErrorAction Stop
        return @{ status = $response.StatusCode; content = $response.Content }
    } catch {
        $err = $_
        $status = $null
        if ($err.Exception.Response -ne $null) {
            try { $status = [int]($err.Exception.Response.StatusCode.value__) } catch { $status = $err.Exception.Response.StatusCode }
        }
        return @{ status = $status; error = $err }
    }
}

foreach ($case in $cases) {
    $id = $case.id
    $scenario = $case.scenario
    $payload = $case.payload
    $expected = $case.expect
    $timeout = if ($case.ContainsKey('timeout')) { $case.timeout } else { 10 }
    $headers = @{ }
    if ($case.ContainsKey('headers')) { $case.headers.GetEnumerator() | ForEach-Object { $headers[$_.Key] = $_.Value } }

    Write-Output ("--- Running case {0}: {1} ---" -f $id,$scenario)
    $res = Try-Invoke -uri $endpoint -body $payload -headers $headers -timeoutSec $timeout

    $pass = $false
    $status = $res.status

    if ($expected -is [string] -and $expected -eq 'timeout') {
        if ($res.error -and $res.error.ToString().ToLower().Contains('timed out')) { $pass = $true }
    } else {
        if ($expected -is [array]) {
            if ($expected -contains $status) { $pass = $true }
        } else {
            if ($status -eq $expected) { $pass = $true }
        }
    }

    # Additional content checks for 200
    $detail = ''
    if ($status -eq 200 -and $res.content) {
        try {
            $obj = $res.content | ConvertFrom-Json -ErrorAction Stop
            $missingKeys = @()
            if ($case.expectKeys -and $case.expectKeys.Count -gt 0) {
                foreach ($k in $case.expectKeys) {
                    if (-not $obj.PSObject.Properties.Name -contains $k) { $missingKeys += $k }
                }
            }
            if ($missingKeys.Count -gt 0) { $detail = "Missing keys: $($missingKeys -join ',')"; $pass = $false }
        } catch {
            $detail = 'Response not JSON or parse error.'
            $pass = $false
        }
    }

    if ($expected -is [array]) { $expectedStr = $expected -join ',' } else { $expectedStr = $expected }
    $result = [PSCustomObject]@{
        id = $id
        scenario = $scenario
        expected = $expectedStr
        status = $status
        pass = $pass
        detail = $detail
    }
    $results += $result
    Write-Output ("Result: {0} - status={1} pass={2} {3}" -f $id,$status,$pass,$detail)
}

$outCsv = 'tests/bureau_test_results.csv'
$results | Export-Csv -Path $outCsv -NoTypeInformation -Force
Write-Output "Finished. Results exported to $outCsv"
