param()

$baseUrl = 'http://localhost:8000'
$endpoint = "$baseUrl/api/transferencias/transferir"

Write-Output "Base URL: $baseUrl"
Write-Output "Endpoint: $endpoint"

$cases = @(
    @{ id=1; scenario='Path feliz'; payload=@{ origen='ACCT-ORIG-100'; destino='ACCT-DST-200'; monto=10000; moneda='COP' }; expect=200 },
    @{ id=2; scenario='Exceder límite diario'; payload=@{ origen='ACCT-ORIG-101'; destino='ACCT-DST-201'; monto=2000 }; expect=@(400,403) },
    @{ id=3; scenario='Exceder límite mensual'; payload=@{ origen='ACCT-ORIG-102'; destino='ACCT-DST-202'; monto=200000 }; expect=@(400,403) },
    @{ id=4; scenario='Saldo insuficiente'; payload=@{ origen='ACCT-ORIG-103'; destino='ACCT-DST-203'; monto=1000 }; expect=@(400,402) },
    @{ id=5; scenario='OTP inválido monto alto'; payload=@{ origen='ACCT-ORIG-104'; destino='ACCT-DST-204'; monto=1500000; otp='123456' }; expect=@(400,401) },
    @{ id=6; scenario='Horario mantenimiento'; payload=@{ origen='ACCT-ORIG-105'; destino='ACCT-DST-205'; monto=5000; timestamp='2025-12-10T01:30:00' }; expect=@(409,503) },
    @{ id=7; scenario='Cuenta destino inválida'; payload=@{ origen='ACCT-ORIG-106'; destino='ACCT-UNKNOWN-999'; monto=1000 }; expect=@(400,404) },
    @{ id=8; scenario='Transferencia mínima 0.01'; payload=@{ origen='ACCT-ORIG-107'; destino='ACCT-DST-207'; monto=0.01 }; expect=200 },
    @{ id=9; scenario='Monto negativo'; payload=@{ origen='ACCT-ORIG-108'; destino='ACCT-DST-208'; monto=-1000 }; expect=400 },
    @{ id=10; scenario='Decimales excesivos'; payload=@{ origen='ACCT-ORIG-109'; destino='ACCT-DST-209'; monto=100.1234 }; expect=@(400,200) },
    @{ id=11; scenario='Concurrencia 2 simultáneas'; payload=@{ origen='ACCT-ORIG-110'; destinoA='ACCT-DST-210'; destinoB='ACCT-DST-211'; monto=30000 }; expect='concurrency' },
    @{ id=12; scenario='Cuenta origen bloqueada'; payload=@{ origen='ACCT-ORIG-111'; destino='ACCT-DST-212'; monto=100 }; expect=@(400,403) },
    @{ id=13; scenario='Origen = Destino'; payload=@{ origen='ACCT-ORIG-112'; destino='ACCT-ORIG-112'; monto=1000 }; expect=400 },
    @{ id=14; scenario='Alta frecuencia / rate-limit'; payload=@{ origen='ACCT-ORIG-113'; destino='ACCT-DST-213'; monto=10 }; expect='rate' },
    @{ id=15; scenario='Reverso / compensación'; payload=@{ origen='ACCT-ORIG-114'; destino='ACCT-DST-214'; monto=20000 }; expect=@(200,500,502) }
)

function Invoke-Api {
    param($uri,$body,$timeoutSec=15,$headers=@{})
    try {
        $json = $body | ConvertTo-Json -Depth 10
        $res = Invoke-WebRequest -Method Post -Uri $uri -Body $json -ContentType 'application/json' -TimeoutSec $timeoutSec -Headers $headers -UseBasicParsing -ErrorAction Stop
        return @{ status=$res.StatusCode; content=$res.Content }
    } catch {
        $err = $_
        $status = $null
        if ($err.Exception.Response -ne $null) {
            try { $status = [int]($err.Exception.Response.StatusCode.value__) } catch { $status = $err.Exception.Response.StatusCode }
        }
        return @{ status=$status; error=$err }
    }
}

$results = @()

foreach ($case in $cases) {
    Write-Output ("--- Running case {0}: {1} ---" -f $case.id,$case.scenario)
    if ($case.expect -eq 'concurrency') {
        # Start two concurrent jobs
        $payload1 = @{ origen = $case.payload.origen; destino = $case.payload.destinoA; monto = $case.payload.monto }
        $payload2 = @{ origen = $case.payload.origen; destino = $case.payload.destinoB; monto = $case.payload.monto }
        $job1 = Start-Job -ScriptBlock { param($u,$p) Invoke-RestMethod -Method Post -Uri $u -Body ($p | ConvertTo-Json) -ContentType 'application/json' } -ArgumentList $endpoint,$payload1
        $job2 = Start-Job -ScriptBlock { param($u,$p) Invoke-RestMethod -Method Post -Uri $u -Body ($p | ConvertTo-Json) -ContentType 'application/json' } -ArgumentList $endpoint,$payload2
        Wait-Job -Job $job1,$job2 -Timeout 20 | Out-Null
        $r1 = Receive-Job -Job $job1 -ErrorAction SilentlyContinue
        $r2 = Receive-Job -Job $job2 -ErrorAction SilentlyContinue
        Remove-Job -Job $job1,$job2 -Force
        $status1 = if ($r1) { 200 } else { 'error' }
        $status2 = if ($r2) { 200 } else { 'error' }
        $pass = ($status1 -eq 200 -xor $status2 -eq 200)
        $results += [PSCustomObject]@{ id=$case.id; scenario=$case.scenario; expected='concurrency'; status1=$status1; status2=$status2; pass=$pass }
        Write-Output ("Concurrency results: status1={0} status2={1} pass={2}" -f $status1,$status2,$pass)
        continue
    }

    if ($case.expect -eq 'rate') {
        # fire 12 quick requests
        $success = 0; $fail = 0
        for ($i=0;$i -lt 12;$i++) {
            $p = @{ origen=$case.payload.origen; destino=$case.payload.destino; monto=$case.payload.monto }
            $r = Invoke-Api -uri $endpoint -body $p -timeoutSec 10
            if ($r.status -eq 200) { $success++ } else { $fail++ }
            Start-Sleep -Milliseconds 200
        }
        $results += [PSCustomObject]@{ id=$case.id; scenario=$case.scenario; expected='rate'; success=$success; fail=$fail; pass=($fail -gt 0) }
        Write-Output ("Rate test: success={0} fail={1}" -f $success,$fail)
        continue
    }

    $r = Invoke-Api -uri $endpoint -body $case.payload -timeoutSec 15
    $status = $r.status
    $pass = $false
    if ($case.expect -is [array]) {
        if ($case.expect -contains $status) { $pass = $true }
    } else {
        if ($status -eq $case.expect) { $pass = $true }
    }
    $results += [PSCustomObject]@{ id=$case.id; scenario=$case.scenario; expected=(if ($case.expect -is [array]) { $case.expect -join ',' } else { $case.expect }); status=$status; pass=$pass }
    Write-Output ("Result: {0} - status={1} pass={2}" -f $case.id,$status,$pass)
}

$out = 'tests/transfer_test_results.csv'
$results | Export-Csv -Path $out -NoTypeInformation -Force
Write-Output "Finished. Results exported to $out"
