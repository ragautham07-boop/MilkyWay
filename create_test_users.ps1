# Creates three TEST accounts in milkyway-fa8f0. Every record starts as a pending
# customer (the security rules allow nothing higher); change roles in the console.
$ErrorActionPreference = 'Stop'
$key = 'AIzaSyCL3Jrj4cqJJMOTtgohJI1tsQjSKHpKoHw'
$auth = 'https://identitytoolkit.googleapis.com/v1/accounts'
$db = 'https://firestore.googleapis.com/v1/projects/milkyway-fa8f0/databases/(default)/documents/users'

$accounts = @(
  @{ email = 'r.a.gautham07@gmail.com'; name = 'Gautham (Admin)'; phone = '9000000001' },
  @{ email = 'infinitystudioworks1@gmail.com'; name = 'Test Customer'; phone = '9000000002' },
  @{ email = 'r.a.gautham1000@gmail.com'; name = 'Test Delivery Staff'; phone = '9000000003' }
)

foreach ($a in $accounts) {
  try {
    $body = @{ email = $a.email; password = 'Admin@123'; returnSecureToken = $true } | ConvertTo-Json
    try { $u = Invoke-RestMethod -Method Post -Uri "$($auth):signUp?key=$key" -ContentType 'application/json' -Body $body }
    catch { $u = Invoke-RestMethod -Method Post -Uri "$($auth):signInWithPassword?key=$key" -ContentType 'application/json' -Body $body }

    $text = @{ name = $a.name; phone = $a.phone; email = $a.email; address = 'Tambaram, Chennai'
      lat = '12.9249'; lng = '80.1000'; city = 'Tamil Nadu - Chennai'; route = 'Route 1'
      product = 'Blue'; slot = 'Morning'; role = 'customer' }
    $fields = @{ ml = @{ integerValue = '500' }; qty = @{ integerValue = '1' }
      approved = @{ booleanValue = $false }; pending = @{ nullValue = $null } }
    foreach ($k in $text.Keys) { $fields[$k] = @{ stringValue = $text[$k] } }

    try {
      Invoke-RestMethod -Method Post -Uri "$($db)?documentId=$($u.localId)" -ContentType 'application/json' `
        -Headers @{ Authorization = "Bearer $($u.idToken)" } -Body (@{ fields = $fields } | ConvertTo-Json -Depth 5) | Out-Null
      Write-Host "OK      $($a.email)  UID: $($u.localId)" -ForegroundColor Green
    } catch {
      if ($_.Exception.Response.StatusCode.value__ -eq 409) { Write-Host "EXISTS  $($a.email)  UID: $($u.localId) (record left unchanged)" }
      else { throw }
    }
  } catch {
    Write-Host "FAILED  $($a.email): $($_.ErrorDetails.Message) $($_.Exception.Message)" -ForegroundColor Red
  }
}
