#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$core = Join-Path $repoRoot 'src\Core.ps1'
$tracked = @(
  (Join-Path $repoRoot 'src\Core.ps1'),
  (Join-Path $repoRoot 'src\Gui.ps1'),
  (Join-Path $repoRoot 'src\Worker.ps1')
)

Write-Host "Checking PowerShell syntax..."
foreach ($path in $tracked) {
  $tokens = $null
  $errors = $null
  [void][System.Management.Automation.Language.Parser]::ParseFile(
    $path, [ref]$tokens, [ref]$errors
  )
  if (@($errors).Count -gt 0) {
    $messages = @($errors | ForEach-Object { "$($_.Extent.StartLineNumber): $($_.Message)" })
    throw "Parsing failed ($path): $($messages -join '; ')"
  }
}
Write-Host "PowerShell syntax PASS."

$testDir = Join-Path ([IO.Path]::GetTempPath()) ('svb-regression-' + [guid]::NewGuid().ToString('N'))
New-Item -Path $testDir -ItemType Directory -Force | Out-Null
try {
  $configPath = Join-Path $testDir 'Selective-VPN-Bypass.domains.json'
  if (Test-Path -LiteralPath $configPath) { throw 'Test directory was not empty.' }
  $initial = @(& $core -Action list -ConfigDir $testDir)
  if ($initial.Count -ne 0) { throw "Initial exception list must be empty." }

  $targets = @('example.com', 'example.kr', 'example.wiki', '192.0.2.10')
  foreach ($target in $targets) {
    & $core -Action add -Domain $target -ConfigDir $testDir | Out-Null
  }
  & $core -Action add -Domain 'EXAMPLE.KR' -ConfigDir $testDir | Out-Null
  $saved = @( (& $core -Action list -ConfigDir $testDir) | Sort-Object -Unique )
  if ($saved.Count -ne $targets.Count) {
    throw "Expected $($targets.Count) unique entries, got $($saved.Count): $($saved -join ', ')"
  }
  foreach ($target in $targets) {
    if ($saved -notcontains $target) { throw "Missing saved exception: $target" }
  }

  $json = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
  $persisted = @($json.domains)
  if ($persisted.Count -ne 4) { throw 'Config JSON did not persist the expected entries.' }

  & $core -Action remove -Domain 'example.kr' -ConfigDir $testDir | Out-Null
  $after = @(& $core -Action list -ConfigDir $testDir)
  if ($after.Count -ne 3 -or $after -contains 'example.kr') {
    throw 'Removing one selected item did not preserve the other entries.'
  }

  $invalid = @('https://example.com/path', '*.example.com', '999.999.999.999', 'example.com/path')
  foreach ($value in $invalid) {
    $rejected = $false
    try {
      & $core -Action add -Domain $value -ConfigDir $testDir | Out-Null
    } catch { $rejected = $true }
    if (-not $rejected) { throw "Invalid input was accepted: $value" }
  }
  if (@(& $core -Action list -ConfigDir $testDir).Count -ne 3) {
    throw 'Invalid input changed the saved list.'
  }

  # Import helper functions without touching the network. The list action reads only
  # this temporary JSON file; mocked rules are in-memory.
  . $core -Action list -ConfigDir $testDir | Out-Null
  # Strict canonical IPv4 validation: .NET Framework TryParse alone accepts
  # shorthand and zero-padded octets, which must not pass normalization or
  # elevated recovery-journal validation.
  foreach($badIp in @('1','1.2','1.2.3','010.0.2.1','192.0.2.256','192.0.02.1','0x7f.0.0.1')){
    if(Is-IPv4 $badIp){throw "Non-canonical IPv4 accepted: $badIp"}
  }
  foreach($goodIp in @('0.0.0.0','192.0.2.53','255.255.255.255')){
    if(-not (Is-IPv4 $goodIp)){throw "Canonical IPv4 rejected: $goodIp"}
  }
  if((Normalize-Target '192.0.2.10') -cne '192.0.2.10'){throw 'Canonical IPv4 target changed'}
  foreach($badTarget in @('1.2.3','010.0.2.1','192.0.02.1','192.0.2.256')){
    $rejected=$false
    try{Normalize-Target $badTarget | Out-Null}catch{$rejected=$true}
    if(-not $rejected){throw "Non-canonical IPv4 target accepted: $badTarget"}
  }
  foreach($badRoute in @(
    [pscustomobject]@{prefix='192.0.2.10/32';gateway='1.2.3'},
    [pscustomobject]@{prefix='192.0.2.10/32';gateway='010.0.2.1'},
    [pscustomobject]@{prefix='192.00.2.10/32';gateway='192.0.2.1'}
  )){
    $candidate=[pscustomobject]@{version=5;wifiIndex=9;routes=@($badRoute);pendingRoutes=@();rules=@()}
    $rejected=$false
    try{Assert-RecoveryJournal $candidate}catch{$rejected=$true}
    if(-not $rejected){throw ('Non-canonical recovery route accepted: '+$badRoute.prefix+' '+$badRoute.gateway)}
  }
  $mixedDns=[pscustomobject]@{version=8;ownerId=[guid]::NewGuid().ToString('D');wifiIndex=9;
    rules=@('r1');ruleDetails=@([pscustomobject]@{name='r1';namespace='example.org';servers=@('1.2.3')});
    routes=@();pendingRoutes=@();pendingRules=@()}
  $rejected=$false
  try{Assert-RecoveryJournal $mixedDns}catch{$rejected=$true}
  if(-not $rejected){throw 'Shorthand journal DNS server accepted'}
  $pendingDns=[pscustomobject]@{version=7;ownerId=[guid]::NewGuid().ToString('D');wifiIndex=9;
    rules=@();routes=@();pendingRoutes=@();pendingRules=@([pscustomobject]@{namespace='example.org';servers=@('010.0.2.53')})}
  $rejected=$false
  try{Assert-RecoveryJournal $pendingDns}catch{$rejected=$true}
  if(-not $rejected){throw 'Zero-padded pending DNS server accepted'}
  Write-Host 'Canonical IPv4 boundary PASS: shorthand, zero-padded and out-of-range forms rejected; valid quads preserved.'
  $owned=[pscustomobject]@{
    Name='{00000000-0000-0000-0000-000000000001}'
    Namespace=@('example.com')
    Comment='Selective-VPN-Bypass-owned'
    NameServers=@('168.126.63.1','168.126.63.2')
  }
  if(-not (Test-CompatibleOwnedNrpt $owned 'example.com' @('168.126.63.2','168.126.63.1'))){
    throw 'Owned exact rule with matching DNS should be reusable.'
  }
  $foreign=[pscustomobject]@{Name=$owned.Name;Namespace=@('example.com');Comment='Another-VPN';NameServers=$owned.NameServers}
  if(Test-CompatibleOwnedNrpt $foreign 'example.com' @('168.126.63.1','168.126.63.2')){
    throw 'A foreign rule must never be adopted.'
  }
  $otherDns=[pscustomobject]@{Name=$owned.Name;Namespace=@('example.com');Comment=$owned.Comment;NameServers=@('1.1.1.1')}
  if(Test-CompatibleOwnedNrpt $otherDns 'example.com' @('168.126.63.1','168.126.63.2')){
    throw 'A tagged rule with mismatched DNS must be rejected.'
  }
  $otherScope=[pscustomobject]@{Name=$owned.Name;Namespace=@('.example.com');Comment=$owned.Comment;NameServers=$owned.NameServers}
  if(Test-CompatibleOwnedNrpt $otherScope 'example.com' @('168.126.63.1','168.126.63.2')){
    throw 'Exact-name and subdomain namespaces are not interchangeable.'
  }
  $multi=[pscustomobject]@{Name=$owned.Name;Namespace=@('example.com','.example.com');Comment=$owned.Comment;NameServers=$owned.NameServers}
  if(Test-CompatibleOwnedNrpt $multi 'example.com' @('168.126.63.1','168.126.63.2')){
    throw 'Multi-namespace rules must not be adopted as exact matches.'
  }
  Write-Host 'NRPT reconciliation predicate PASS: owned exact, foreign, mismatched DNS, wrong namespace, mixed namespace.'

  # A replacement that cannot acquire the destination must not wipe or
  # rewrite the original user data; temporary staging files are disposable.
  $lockedJson=Join-Path $testDir 'atomic-replace-locked.json'
  [IO.File]::WriteAllText($lockedJson,'{"original":"preserve"}',[Text.UTF8Encoding]::new($false))
  $originalLocked=[IO.File]::ReadAllBytes($lockedJson)
  $handle=[IO.File]::Open($lockedJson,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
  $replaceFailed=$false
  try{
   try{Save-Json $lockedJson ([ordered]@{changed=$true})}catch{$replaceFailed=$true}
  }finally{$handle.Dispose()}
  $afterLocked=[IO.File]::ReadAllBytes($lockedJson)
  if(-not $replaceFailed -or
     [Convert]::ToBase64String($originalLocked) -cne [Convert]::ToBase64String($afterLocked)){
   throw 'Blocked atomic Save-Json unexpectedly modified the original document.'
  }
  if(@(Get-ChildItem -LiteralPath $testDir -Filter 'atomic-replace-locked.json.*.tmp').Count -ne 0){
   throw 'Blocked Save-Json left temporary JSON staging files.'
  }
  Write-Host 'Atomic save failure PASS: locked destination preserved and temporary files removed.'

  # Pure route identity and journal reconciliation regression tests.
  $rec=[pscustomobject]@{prefix='192.0.2.10/32';gateway='192.0.2.1'}
  $mockRoute=[pscustomobject]@{DestinationPrefix='192.0.2.10/32';NextHop='192.0.2.1';InterfaceIndex=9;RouteMetric=1}
  if(-not (Test-ManagedRouteMatch $mockRoute $rec 9)){throw 'Exact managed route rejected'}
  foreach($bad in @(
    [pscustomobject]@{DestinationPrefix='192.0.2.10/32';NextHop='192.0.2.2';InterfaceIndex=9;RouteMetric=1},
    [pscustomobject]@{DestinationPrefix='192.0.2.10/32';NextHop='192.0.2.1';InterfaceIndex=15;RouteMetric=1},
    [pscustomobject]@{DestinationPrefix='192.0.2.10/32';NextHop='192.0.2.1';InterfaceIndex=9;RouteMetric=20}
  )){
    if(Test-ManagedRouteMatch $bad $rec 9){throw 'Unmanaged route was incorrectly accepted'}
  }
  $st=[pscustomobject]@{routes=@();pendingRoutes=@($rec)}
  $pending=@(Route-Records $st)
  if($pending.Count -ne 1 -or $pending[0].prefix -ne '192.0.2.10/32'){
    throw 'Pending route was not available for crash recovery.'
  }
  $st.routes=@($rec)
  if(@(Route-Records $st).Count -ne 1){throw 'Committed and pending records must deduplicate'}
  $legacy=[pscustomobject]@{routes=@($rec)}
  if(@(Route-Records $legacy).Count -ne 1){throw 'Legacy state without pendingRoutes is not handled'}
  Write-Host 'Route journal tests PASS: pending/crash, dedupe, legacy, strict route tuple.'

  # Validation must reject malformed or overbroad journal records before an
  # elevated restore begins. Legacy valid v5 records remain acceptable.
  $safeJournal=[pscustomobject]@{
    version=5;wifiIndex=9;routes=@($rec);pendingRoutes=@();rules=@()
  }
  Assert-RecoveryJournal $safeJournal
  $invalidCases=@(
    [pscustomobject]@{version=5;wifiIndex=9;routes=@([pscustomobject]@{prefix='0.0.0.0/0';gateway='192.0.2.1'});pendingRoutes=@();rules=@()},
    [pscustomobject]@{version=5;wifiIndex=9;routes=@([pscustomobject]@{prefix='192.0.2.10/32';gateway='not-an-ip'});pendingRoutes=@();rules=@()},
    [pscustomobject]@{version=7;wifiIndex=9;routes=@();pendingRoutes=@();rules=@()},
    [pscustomobject]@{version=400;wifiIndex=9;routes=@();pendingRoutes=@();rules=@()},
    [pscustomobject]@{version=5;wifiIndex=-1;routes=@();pendingRoutes=@();rules=@()}
  )
  foreach($candidate in $invalidCases){
    $rejected=$false
    try{Assert-RecoveryJournal $candidate}catch{$rejected=$true}
    if(-not $rejected){throw 'A malformed or overbroad recovery journal was accepted'}
    $classification=Inspect-JournalSnapshot $candidate @() @()
    if($classification.Code -ne 'UNKNOWN'){throw 'Inspector treated malformed journal as valid'}
  }
  Write-Host 'Recovery journal structural fail-closed PASS: legacy valid, invalid version/owner/interface/route.'
  $badCompletion=[pscustomobject]@{
   version=7;ownerId=[guid]::NewGuid().ToString('D');wifiIndex=9;
   routes=@($rec);pendingRoutes=@();rules=@();pendingRules=@();
   restoreDoneRules=@('unrecorded-rule');restoreDoneIntents=@();restoreDoneRoutes=@()
  }
  $completionRejected=$false
  try{Assert-RecoveryJournal $badCompletion}catch{$completionRejected=$true}
  if(-not $completionRejected){throw 'Unrecognized terminal entry was trusted'}
  Write-Host 'Completion record validation PASS: unrecorded terminal identity rejected.'

  # Migration advice is informational and must never create a privileged
  # store or grant deletion authority from an old portable journal.
  $migrationCases=@(
   @{state=$null;code='NO_LOCAL_JOURNAL'},
   @{state=$safeJournal;code='BLOCKED_LEGACY_OWNER'},
   @{state=[pscustomobject]@{version=8;ownerId=[guid]::NewGuid().ToString('D');wifiIndex=9;rules=@();ruleDetails=@();routes=@();pendingRules=@();pendingRoutes=@()};code='EMPTY_JOURNAL_REVIEW'},
   @{state=[pscustomobject]@{version=7;ownerId=[guid]::NewGuid().ToString('D');wifiIndex=9;rules=@();routes=@($rec);pendingRules=@();pendingRoutes=@()};code='BLOCKED_RECORDED_OBJECTS'},
   @{state=[pscustomobject]@{version=7;ownerId=[guid]::NewGuid().ToString('D');wifiIndex=9;rules=@();routes=@();pendingRules=@([pscustomobject]@{namespace='example.org';servers=@('192.0.2.53')});pendingRoutes=@()};code='BLOCKED_PENDING'},
   @{state=[pscustomobject]@{version=8;ownerId=[guid]::NewGuid().ToString('D');wifiIndex=9;rules=@();ruleDetails=@();routes=@();pendingRules=@();pendingRoutes=@($rec)};code='BLOCKED_PENDING'},
   @{state=[pscustomobject]@{version=8;ownerId=[guid]::NewGuid().ToString('D');wifiIndex=9;rules=@('managed-rule');ruleDetails=@([pscustomobject]@{name='managed-rule';namespace='example.org';servers=@('192.0.2.53')});routes=@();pendingRules=@();pendingRoutes=@()};code='BLOCKED_RECORDED_OBJECTS'},
   @{state=[pscustomobject]@{version=999;wifiIndex=9;rules=@();routes=@()};code='BLOCKED_INVALID_JOURNAL'}
  )
  foreach($case in $migrationCases){
   $gate=Get-JournalMigrationGate $case.state
   if($gate.Code -cne $case.code){throw ('Migration gate mismatch: expected '+$case.code+' got '+$gate.Code)}
  }
  Write-Host 'Privileged journal migration gate PASS: absent, legacy, pending, recorded, malformed, empty-review; no writes.'




  # A separate PowerShell process must not acquire the same named mutex.
  $lock=Enter-ConfigLock
  try{
    $probe=Join-Path $testDir 'lock-probe.ps1'
    @'
param([string]$Core,[string]$Dir)
$ErrorActionPreference='Stop'
. $Core -Action list -ConfigDir $Dir | Out-Null
try {
  $held=Enter-ConfigLock
  if($null -ne $held){$held.ReleaseMutex();$held.Dispose()}
  exit 7
} catch {
  if($_.Exception.Message -match 'Another operation is running'){exit 0}
  exit 8
}
'@ | Set-Content -LiteralPath $probe -Encoding UTF8
    $exe=Join-Path $PSHOME 'powershell.exe'
    & $exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $probe -Core $core -Dir $testDir
    if($LASTEXITCODE -ne 0){throw "Independent process lock isolation failed: exit $LASTEXITCODE"}
  }finally{
    $lock.ReleaseMutex()
    $lock.Dispose()
  }
  Write-Host 'Cross-process single-writer mutex PASS.'

  # Different portable folders must not concurrently perform network writes.
  $otherDir=Join-Path $testDir 'other-portable'
  New-Item -ItemType Directory -Path $otherDir -Force|Out-Null
  $probeNetwork=Join-Path $testDir 'network-lock-probe.ps1'
  @'
param([string]$Core,[string]$Dir)
$ErrorActionPreference='Stop'
. $Core -Action list -ConfigDir $Dir | Out-Null
try{
 $lock=Enter-NetworkLock
 if($null -ne $lock){$lock.ReleaseMutex();$lock.Dispose()}
 exit 7
}catch{
 if($_.Exception.Message -match 'Another network operation'){exit 0}
 exit 8
}
'@|Set-Content -LiteralPath $probeNetwork -Encoding UTF8
  $networkLock=Enter-NetworkLock
  try {
    & $exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $probeNetwork -Core $core -Dir $otherDir
    if($LASTEXITCODE -ne 0){throw "Cross-folder network lock failed: exit $LASTEXITCODE"}
  } finally {
    $networkLock.ReleaseMutex()
    $networkLock.Dispose()
  }
  Write-Host 'Cross-folder same-session network mutex PASS.'


  # End-to-end Restore-Own with mocked Windows NetTCPIP cmdlets:
  # same destination prefix, but one is owned and the other is foreign.
  $script:removedRoutes=@()
  $script:routeGone=$false
  function Get-NetAdapter {
    [CmdletBinding()]
    param([string]$Name)
    $idx=if($script:mockIfIndex){[int]$script:mockIfIndex}else{9}
    return [pscustomobject]@{ifIndex=$idx;Name=$Name}
  }
  function Get-NetRoute {
    [CmdletBinding()]
    param([int]$InterfaceIndex,[string]$AddressFamily)
    $owned=[pscustomobject]@{DestinationPrefix='192.0.2.10/32';NextHop='192.0.2.1';InterfaceIndex=9;RouteMetric=1}
    if($script:duplicateRoutes){return @($owned,$owned)}
    $foreign=[pscustomobject]@{DestinationPrefix='192.0.2.10/32';NextHop='192.0.2.254';InterfaceIndex=9;RouteMetric=1}
    if($script:routeGone){return @($foreign)}
    return @($owned,$foreign)
  }
  function Remove-NetRoute {
    [CmdletBinding(SupportsShouldProcess=$true)]
    param([object]$InputObject)
    $script:removedRoutes+=,$InputObject
    $script:routeGone=$true
  }
  $journal=[ordered]@{version=5;wifiIndex=9;routes=@();pendingRoutes=@($rec);rules=@()}
  Save-Json $StatePath $journal
  Restore-Own | Out-Null
  if($script:removedRoutes.Count -ne 1 -or $script:removedRoutes[0].NextHop -ne '192.0.2.1'){
    throw 'Restore removed an unmanaged same-prefix route or missed pending route.'
  }
  if(Test-Path -LiteralPath $StatePath){throw 'Successful mocked Restore did not remove completed state file.'}
  Write-Host 'Mocked Restore PASS: pending route removed, same-prefix foreign route retained.'

  $script:duplicateRoutes=$true
  $script:removedRoutes=@()
  Save-Json $StatePath $journal
  $duplicateBlocked=$false
  try{Restore-Own|Out-Null}catch{$duplicateBlocked=$true}
  if(-not $duplicateBlocked -or $script:removedRoutes.Count -ne 0 -or -not (Test-Path -LiteralPath $StatePath)){
    throw 'Ambiguous identical route was removed or journal discarded.'
  }
  Remove-Item -LiteralPath $StatePath -Force
  $script:duplicateRoutes=$false
  Write-Host 'Ambiguous duplicate route Restore fail-closed PASS.'


  # Simulate a crash after NRPT creation but before its Windows-assigned ID
  # can be saved in completed rules. No live DNS settings are modified.
  $script:mockNrpt=@(
    [pscustomobject]@{Name='mock-owned-guid';Namespace=@('example.org');Comment='Selective-VPN-Bypass-owned';NameServers=@('192.0.2.53')},
    [pscustomobject]@{Name='mock-foreign-guid';Namespace=@('foreign.org');Comment='Other software';NameServers=@('192.0.2.53')}
  )
  $script:removedNrpt=@()
  function Get-DnsClientNrptRule {
    [CmdletBinding()]
    param([string]$Name)
    if($Name){return @($script:mockNrpt|Where-Object{$_.Name -eq $Name})}
    return $script:mockNrpt
  }
  function Remove-DnsClientNrptRule {
    [CmdletBinding()]
    param([string]$Name,[switch]$Force)
    $script:removedNrpt+=,$Name
    $script:mockNrpt=@($script:mockNrpt|Where-Object{$_.Name -ne $Name})
  }
  $pendingRule=[pscustomobject]@{namespace='example.org';servers=@('192.0.2.53')}
  $state6=[ordered]@{version=6;wifiIndex=9;routes=@();pendingRoutes=@();rules=@();pendingRules=@($pendingRule)}
  if(@(Pending-NrptRecords $state6).Count -ne 1){throw 'Pending NRPT journal record was lost'}
  Save-Json $StatePath $state6
  Restore-Own | Out-Null
  if(($script:removedNrpt -join ',') -ne 'mock-owned-guid'){throw 'Pending recovery removed a foreign rule or missed the owned rule'}
  if(Test-Path -LiteralPath $StatePath){throw 'Successful pending NRPT Restore left state behind'}
  Write-Host 'Mocked NRPT crash recovery PASS: exact owner removed, foreign namespace preserved.'

  # A tagged-but-unrelated policy must not be deleted and the recovery
  # journal must remain so manual remediation is possible.
  $script:mockNrpt=@([pscustomobject]@{Name='mock-foreign-conflict';Namespace=@('example.org');Comment='Unrelated';NameServers=@('192.0.2.53')})
  $script:removedNrpt=@()
  Save-Json $StatePath $state6
  $refused=$false
  try{Restore-Own | Out-Null}catch{$refused=$true}
  if(-not $refused -or $script:removedNrpt.Count -ne 0 -or -not (Test-Path -LiteralPath $StatePath)){
    throw 'Conflicting NRPT policy was deleted or pending state was discarded.'
  }
  Remove-Item -LiteralPath $StatePath -Force
  Write-Host 'NRPT collision safety PASS: foreign policy refused, journal retained.'

  # An ambiguous late route must block preflight *before* any earlier NRPT deletion.
  $script:mockNrpt=@([pscustomobject]@{
    Name='preflight-owned';Namespace=@('example.org');
    Comment='Selective-VPN-Bypass-owned';NameServers=@('192.0.2.53')
  })
  $script:removedNrpt=@()
  $script:removedRoutes=@()
  $script:routeGone=$false
  $script:duplicateRoutes=$true
  $mixed=[ordered]@{
    version=6;wifiIndex=9;rules=@('preflight-owned');pendingRules=@();
    routes=@($rec);pendingRoutes=@()
  }
  Save-Json $StatePath $mixed
  $blocked=$false
  try{Restore-Own|Out-Null}catch{$blocked=$true}
  if(-not $blocked -or $script:removedNrpt.Count -gt 0 -or $script:removedRoutes.Count -gt 0 -or -not (Test-Path $StatePath)){
    throw 'Restore touched NRPT before detecting an ambiguous route in preflight.'
  }
  $script:duplicateRoutes=$false
  Remove-Item -LiteralPath $StatePath -Force
  Write-Host 'Restore all-object preflight PASS: late route ambiguity prevents earlier DNS deletion.'

  # Successful mutation without OS disappearance must NOT clear recovery state.
  $script:mockNrpt=@([pscustomobject]@{
    Name='stubborn-owned';Namespace=@('example.org');
    Comment='Selective-VPN-Bypass-owned';NameServers=@('192.0.2.53')
  })
  $script:removedNrpt=@()
  $script:routeGone=$true
  Save-Json $StatePath ([ordered]@{
    version=6;wifiIndex=9;rules=@('stubborn-owned');pendingRules=@();
    routes=@();pendingRoutes=@()
  })
  function Remove-DnsClientNrptRule {
    [CmdletBinding()]
    param([string]$Name,[switch]$Force)
    $script:removedNrpt+=,$Name
    # A mocked API reports success without actually removing its OS object.
  }
  $postFailed=$false
  try{Restore-Own|Out-Null}catch{$postFailed=$true}
  if(-not $postFailed -or $script:removedNrpt.Count -eq 0 -or -not (Test-Path $StatePath)){
    throw 'Restore trusted removal exit status without verifying absence.'
  }
  Remove-Item -LiteralPath $StatePath -Force
  function Remove-DnsClientNrptRule {
    [CmdletBinding()]
    param([string]$Name,[switch]$Force)
    $script:removedNrpt+=,$Name
    $script:mockNrpt=@($script:mockNrpt|Where-Object{$_.Name -ne $Name})
  }
  Write-Host 'Restore postcondition PASS: API-reported success but OS rule remains keeps journal.'

  # An NRPT policy removed externally (or by OS reset) is already absent.
  # Preflight must not mistake an empty array for one ambiguous rule.
  $script:mockNrpt=@()
  $script:removedNrpt=@()
  Save-Json $StatePath ([ordered]@{
    version=6;wifiIndex=9;rules=@('already-absent-rule');
    pendingRules=@();routes=@();pendingRoutes=@()
  })
  Restore-Own|Out-Null
  if((Test-Path $StatePath) -or $script:removedNrpt.Count -ne 0){
    throw 'An already-absent NRPT rule blocked Restore or caused deletion'
  }
  Write-Host 'Missing NRPT convergence PASS: empty inventory treated as absent.'


  # Partial success must persist a terminal record for the first rule. Even if
  # another software recreates that Name, retry may not delete it again.
  $script:mockNrpt=@(
   [pscustomobject]@{Name='done-once';Namespace=@('done.example');Comment='Selective-VPN-Bypass-owned';NameServers=@('192.0.2.53')},
   [pscustomobject]@{Name='fail-second';Namespace=@('later.example');Comment='Selective-VPN-Bypass-owned';NameServers=@('192.0.2.53')}
  )
  $script:removedNrpt=@()
  $script:failSecond=$true
  Save-Json $StatePath ([ordered]@{
   version=6;wifiIndex=9;rules=@('done-once','fail-second');routes=@();
   pendingRoutes=@();pendingRules=@()
  })
  function Remove-DnsClientNrptRule {
   [CmdletBinding()]
   param([string]$Name,[switch]$Force)
   if($Name -eq 'fail-second' -and $script:failSecond){throw 'Injected second-rule failure'}
   $script:removedNrpt+=,$Name
   $script:mockNrpt=@($script:mockNrpt|Where-Object{$_.Name -cne $Name})
  }
  $partialFailure=$false
  try{Restore-Own|Out-Null}catch{$partialFailure=$true}
  if(-not $partialFailure -or -not (Test-Path $StatePath)){throw 'Partial restore did not retain its journal'}
  $reloaded=Get-Content $StatePath -Raw|ConvertFrom-Json
  $partialReport=Inspect-JournalSnapshot $reloaded $script:mockNrpt @()
  if($partialReport.Code -ne 'RESTORE_PARTIAL' -or $partialReport.Completed -ne 1){
   throw 'Inspector mislabels a confirmed completed deletion as missing or fully restored'
  }
  if(@($reloaded.restoreDoneRules) -cnotcontains 'done-once' -or
     @($reloaded.restoreDoneRules) -ccontains 'fail-second'){
   throw 'Terminal state was not durably recorded after the first successful deletion'
  }
  $script:mockNrpt+=,[pscustomobject]@{
   Name='done-once';Namespace=@('new-owner.example');Comment='Foreign replacement';NameServers=@('192.0.2.53')
  }
  $script:failSecond=$false
  Restore-Own|Out-Null
  if((Test-Path $StatePath) -or @($script:removedNrpt|Where-Object{$_ -eq 'done-once'}).Count -ne 1 -or
     @($script:mockNrpt|Where-Object{$_.Name -eq 'done-once' -and $_.Comment -eq 'Foreign replacement'}).Count -ne 1){
   throw 'Retry deleted a terminally completed identity or failed to converge'
  }
  Write-Host 'Restore completion journal PASS: first success persists, later failure retains state, retry skips replacement.'

  # An ActiveStore route can disappear after reboot even if the adapter index
  # changes. Its absence is not a reason to keep a journal forever.
  $script:routeGone=$true
  $script:mockIfIndex=15
  $script:removedRoutes=@()
  $script:mockNrpt=@()
  Save-Json $StatePath ([ordered]@{
   version=6;wifiIndex=9;routes=@($rec);pendingRoutes=@();rules=@();pendingRules=@()
  })
  Restore-Own|Out-Null
  if((Test-Path $StatePath) -or $script:removedRoutes.Count -ne 0){
   throw 'Reboot-style absent ActiveStore route did not converge without deletion.'
  }
  $script:routeGone=$false
  Save-Json $StatePath ([ordered]@{
   version=6;wifiIndex=9;routes=@($rec);pendingRoutes=@();rules=@();pendingRules=@()
  })
  $indexRejected=$false
  try{Restore-Own|Out-Null}catch{$indexRejected=$true}
  if(-not $indexRejected -or $script:removedRoutes.Count -ne 0 -or -not (Test-Path $StatePath)){
   throw 'Changed adapter with still-present recorded route was not blocked.'
  }
  Remove-Item -LiteralPath $StatePath -Force
  $script:mockIfIndex=9
  Write-Host 'Reboot convergence PASS: absent route completes; still-present route with changed interface blocks.'






  # Version-7 ownership is per operation; identical namespace and DNS do not
  # grant permission to restore another portable instance's policy.
  $ownerOne=[guid]::NewGuid().ToString('D')
  $ownerTwo=[guid]::NewGuid().ToString('D')
  $journalOne=[pscustomobject]@{
    version=7;ownerId=$ownerOne;wifiIndex=9;routes=@();pendingRoutes=@();
    rules=@();pendingRules=@([pscustomobject]@{namespace='example.org';servers=@('192.0.2.53')})
  }
  $tagOne=Get-JournalOwnerComment $journalOne
  $tagTwo=Get-JournalOwnerComment ([pscustomobject]@{ownerId=$ownerTwo})
  if($tagOne -ceq $tagTwo){throw 'Two independent journal identities share the same owner tag'}
  $script:mockNrpt=@([pscustomobject]@{
    Name='another-install-rule';Namespace=@('example.org');Comment=$tagTwo;NameServers=@('192.0.2.53')
  })
  $script:removedNrpt=@()
  Save-Json $StatePath $journalOne
  $rejected=$false
  try{Restore-Own|Out-Null}catch{$rejected=$true}
  if(-not $rejected -or $script:removedNrpt.Count -ne 0 -or -not (Test-Path -LiteralPath $StatePath)){
    throw 'Restore crossed into a foreign instance or discarded its recovery journal.'
  }
  $report=Inspect-JournalSnapshot $journalOne $script:mockNrpt @()
  if($report.Code -ne 'CONFLICT'){throw 'Inspector did not flag foreign instance tag'}
  $script:mockNrpt=@([pscustomobject]@{
    Name='this-install-rule';Namespace=@('example.org');Comment=$tagOne;NameServers=@('192.0.2.53')
  })
  $script:removedNrpt=@()
  Restore-Own|Out-Null
  if(($script:removedNrpt -join ',') -ne 'this-install-rule' -or (Test-Path -LiteralPath $StatePath)){
    throw 'Matching v7 journal identity failed recovery'
  }
  $lostIdentity=$false
  try{[void](Get-JournalOwnerComment ([pscustomobject]@{version=7}))}catch{$lostIdentity=$true}
  if(-not $lostIdentity){throw 'A v7 journal with missing identity downgraded to the legacy owner tag'}
  if((Get-JournalOwnerComment ([pscustomobject]@{version=6})) -cne 'Selective-VPN-Bypass-owned'){
    throw 'Legacy v6 journal ownership must remain readable'
  }
  $badIdentity=$false
  try{[void](Get-JournalOwnerComment ([pscustomobject]@{ownerId='invalid'}))}catch{$badIdentity=$true}
  if(-not $badIdentity){throw 'Invalid journal identity was silently downgraded to legacy owner'}
  Write-Host 'Per-operation ownership PASS: two-instance conflict, matching recovery, invalid GUID, legacy behavior.'

  # v8 must not remove a same-name, same-comment NRPT whose DNS tuple changed.
  $ownerEight=[guid]::NewGuid().ToString('D')
  $state8=[pscustomobject]@{
   version=8;ownerId=$ownerEight;wifiIndex=9;rules=@('v8-rule');
   ruleDetails=@([pscustomobject]@{name='v8-rule';namespace='example.org';servers=@('192.0.2.53')});
   routes=@();pendingRoutes=@();pendingRules=@()
  }
  Assert-RecoveryJournal $state8
  $v8Comment=Get-JournalOwnerComment $state8
  $script:mockNrpt=@([pscustomobject]@{
   Name='v8-rule';Namespace=@('modified.example');Comment=$v8Comment;NameServers=@('192.0.2.53')
  })
  $script:removedNrpt=@()
  Save-Json $StatePath $state8
  $blocked8=$false
  try{Restore-Own|Out-Null}catch{$blocked8=$true}
  if(-not $blocked8 -or $script:removedNrpt.Count -ne 0 -or -not (Test-Path $StatePath)){
   throw 'v8 removed an NRPT with a changed namespace.'
  }
  if((Inspect-JournalSnapshot $state8 $script:mockNrpt @()).Code -ne 'CONFLICT'){
   throw 'v8 Inspector failed to flag changed policy namespace.'
  }
  $script:mockNrpt=@([pscustomobject]@{
   Name='v8-rule';Namespace=@('example.org');Comment=$v8Comment;NameServers=@('192.0.2.54')
  })
  $blocked8=$false
  try{Restore-Own|Out-Null}catch{$blocked8=$true}
  if(-not $blocked8 -or $script:removedNrpt.Count -ne 0){throw 'v8 removed policy with changed DNS servers'}
  $script:mockNrpt=@([pscustomobject]@{
   Name='v8-rule';Namespace=@('example.org');Comment=$v8Comment;NameServers=@('192.0.2.53')
  })
  Restore-Own|Out-Null
  if((Test-Path $StatePath) -or ($script:removedNrpt -join ',') -ne 'v8-rule'){
   throw 'v8 exact NRPT tuple could not be safely recovered.'
  }
  $bad8=[pscustomobject]@{
   version=8;ownerId=$ownerEight;wifiIndex=9;rules=@('v8-rule');
   ruleDetails=@();routes=@();pendingRoutes=@();pendingRules=@()
  }
  $badRejected=$false
  try{Assert-RecoveryJournal $bad8}catch{$badRejected=$true}
  if(-not $badRejected){throw 'v8 missing identity metadata was accepted.'}
  Write-Host 'v8 committed NRPT identity PASS: changed namespace/DNS rejected, exact tuple restored, missing metadata refused.'

  # Preflight must take a single snapshot for N committed NRPT rules.
  $script:mockNrpt=@(
   [pscustomobject]@{Name='snapshot-a';Namespace=@('a.example');Comment='Selective-VPN-Bypass-owned';NameServers=@('192.0.2.53')},
   [pscustomobject]@{Name='snapshot-b';Namespace=@('b.example');Comment='Selective-VPN-Bypass-owned';NameServers=@('192.0.2.53')}
  )
  $script:nrptInventoryReads=0
  function Get-DnsClientNrptRule {
   [CmdletBinding()]
   param([string]$Name)
   $script:nrptInventoryReads++
   if($Name){return @($script:mockNrpt|Where-Object{$_.Name -eq $Name})}
   return $script:mockNrpt
  }
  $snapshotJournal=[pscustomobject]@{
   version=6;wifiIndex=9;rules=@('snapshot-a','snapshot-b');
   routes=@();pendingRoutes=@();pendingRules=@()
  }
  $preflight=Get-RestorePreflight $snapshotJournal
  if($preflight.RuleNames.Count -ne 2 -or $script:nrptInventoryReads -ne 1){
   throw 'Preflight queried Windows NRPT separately for each committed rule.'
  }
  Write-Host 'NRPT preflight efficiency PASS: two recorded rules resolved from one Windows snapshot.'



  # Read-only Recovery Inspector classification matrix (no network writes).
  $mockOwned=[pscustomobject]@{
    Name='managed-rule';Namespace=@('example.org');Comment='Selective-VPN-Bypass-owned';NameServers=@('192.0.2.53')
  }
  $mockOwnedRoute=[pscustomobject]@{
    DestinationPrefix='192.0.2.10/32';NextHop='192.0.2.1';InterfaceIndex=9;RouteMetric=1
  }
  $complete=[pscustomobject]@{
    version=6;wifiIndex=9;rules=@('managed-rule');pendingRules=@();
    routes=@($rec);pendingRoutes=@()
  }
  $emptyJournal=[pscustomobject]@{version=6;wifiIndex=9;rules=@();routes=@();pendingRules=@();pendingRoutes=@()}
  $emptyResult=Inspect-JournalSnapshot $emptyJournal @() @()
  if($emptyResult.Code -ne 'INCOMPLETE'){throw 'Empty recovery journal must never imply verified applied state'}
  $matched=Inspect-JournalSnapshot $complete @($mockOwned) @($mockOwnedRoute)
  if($matched.Code -ne 'MATCHED_SNAPSHOT'){throw "Expected matching snapshot, got $($matched.Code)"}
  $none=Inspect-JournalSnapshot $null @() @()
  if($none.Code -ne 'NO_JOURNAL'){throw 'No journal must not be treated as verified clean'}
  $partial=Inspect-JournalSnapshot ([pscustomobject]@{
    version=6;wifiIndex=9;rules=@();routes=@();pendingRules=@(
      [pscustomobject]@{namespace='example.org';servers=@('192.0.2.53')}
    );pendingRoutes=@()
  }) @($mockOwned) @()
  if($partial.Code -ne 'INCOMPLETE'){throw 'Pending DNS journal must be incomplete'}
  $missing=Inspect-JournalSnapshot $complete @() @($mockOwnedRoute)
  if($missing.Code -ne 'MISMATCH'){throw 'Missing recorded DNS rule must be mismatch'}
  $conflict=Inspect-JournalSnapshot $complete @(
    [pscustomobject]@{Name='managed-rule';Namespace=@('example.org');Comment='foreign';NameServers=@('192.0.2.53')}
  ) @($mockOwnedRoute)
  if($conflict.Code -ne 'CONFLICT'){throw 'Foreign DNS with same ID must be conflict'}
  $unreadable=Inspect-JournalSnapshot ([pscustomobject]@{version=6;wifiIndex=9}) @() @()
  if($unreadable.Code -ne 'UNKNOWN'){throw 'Malformed schema must be unknown'}
  Write-Host 'Recovery Inspector PASS: matched, no journal, empty journal, pending, missing, conflict, invalid schema.'

  $noneCounts=Inspect-JournalSnapshot $null @() @()
  foreach($name in @('Rules','Routes','Missing','Conflicts','Pending','Completed')){
   if($null -eq $noneCounts.PSObject.Properties[$name] -or $noneCounts.$name -ne 0){
    throw ('Absent journal omits a zero-valued diagnostic counter: '+$name)
   }
  }
  $sensitiveReport=[pscustomobject]@{
   Code='CONFLICT';Reason='Private target secret.example.org with 198.51.100.25 and C:\Users\private';
   Rules=2;Routes=3;Missing=1;Conflicts=1;Pending=0;Completed=1
  }
  $redacted=Get-RedactedDiagnosticSummary $sensitiveReport 'OK' 'BLOCKED_RECORDED_OBJECTS' 'ACL_UNVERIFIED' 2
  $redactedJson=$redacted|ConvertTo-Json -Compress
  foreach($private in @('secret.example.org','198.51.100.25','C:\Users\private')){
   if($redactedJson.Contains($private)){throw 'Support report leaked identifying network or filesystem data'}
  }
  if($redacted.Format -ne 'SVB-DIAG-v1' -or $redacted.Conflicts -ne 1 -or
     $redacted.VerifiedTraffic -ne $false -or $redacted.Unattributed -ne 2){
   throw 'Redacted diagnostic report omitted required safe status fields.'
  }
  $unknown=Get-RedactedDiagnosticSummary ([pscustomobject]@{
   Code='my-user-secret';Rules='abc';Routes=-9;Missing='12';Conflicts=0;Pending=0;Completed=0
  }) 'secret-value' 'secret-value' 'secret-value' -5
  if($unknown.Journal -ne 'UNKNOWN' -or $unknown.SavedList -ne 'INVALID' -or
     $unknown.Migration -ne 'BLOCKED_UNREADABLE' -or $unknown.Store -ne 'UNKNOWN' -or
     $unknown.Unattributed -ne 0 -or $unknown.Routes -ne 0){
   throw 'Unrecognized diagnostic fields were not sanitized.'
  }
  Write-Host 'Redacted support report PASS: fixed fields, unknown-code sanitization, no domain/IP/path exposure.'


  # Exercise public read-only action, including the normal CLI dispatch path.
  if(Test-Path -LiteralPath $StatePath){throw 'Inspector CLI test requires absent journal'}
  $output=@(& $core -Action inspect -ConfigDir $testDir)
  if(($output -join ' ') -notmatch 'Recovery inspection: NO_JOURNAL'){
    throw ("Read-only inspector dispatch failed: "+($output -join ' '))
  }
  if(Test-Path -LiteralPath $StatePath){throw 'Read-only inspector created or modified a recovery journal'}
  $redactedLine=@($output|Where-Object{[string]$_ -like 'Redacted support summary: *'})
  if($redactedLine.Count -ne 1){throw 'Inspector CLI did not emit exactly one redacted summary.'}
  $safeJson=([string]$redactedLine[0]).Substring('Redacted support summary: '.Length)|ConvertFrom-Json
  if($safeJson.Format -ne 'SVB-DIAG-v1' -or $safeJson.Journal -ne 'NO_JOURNAL' -or
     $safeJson.VerifiedTraffic -ne $false){
   throw 'Inspector CLI redacted summary lost core uncertainty information.'
  }
  Write-Host 'Read-only recovery inspection command PASS: missing journal remains absent.'

  # FileSystemRights.FullControl contains Read bits. A readable directory
  # is not necessarily a broadly writable privileged-store directory.
  $readOnlyRights=[Security.AccessControl.FileSystemRights]::ReadAndExecute
  $writeRights=[Security.AccessControl.FileSystemRights]::Write
  $modifyRights=[Security.AccessControl.FileSystemRights]::Modify
  $aclEditRights=[Security.AccessControl.FileSystemRights]::ChangePermissions
  if((Test-WriteCapableFileRights $readOnlyRights) -or
     -not (Test-WriteCapableFileRights $writeRights) -or
     -not (Test-WriteCapableFileRights $modifyRights) -or
     -not (Test-WriteCapableFileRights $aclEditRights)){
   throw 'ACL diagnostic confused read-only and write-capable access rights.'
  }
  Write-Host 'ACL rights predicate PASS: read-only grants ignored, write and ACL edit detected.'

  # Privileged-store readiness check is observational only. It must neither
  # create an authority directory nor overwrite any existing object.
  $fakeCommonData=Join-Path $testDir 'fake-common-data'
  New-Item -ItemType Directory -Path $fakeCommonData -Force|Out-Null
  $store=Join-Path $fakeCommonData 'SelectiveVPNBypass'
  $initialTrust=Get-PrivilegedStoreHealth $fakeCommonData
  if($initialTrust.Code -ne 'NOT_CONFIGURED' -or (Test-Path -LiteralPath $store)){
   throw 'Trust inspection incorrectly initialized an absent privileged store.'
  }
  # Simulate denied metadata lookup; it must not become NOT_CONFIGURED.
  $deniedStatus=& {
   function Get-Item {
    [CmdletBinding()]
    param([string]$LiteralPath,[switch]$Force)
    throw [UnauthorizedAccessException]::new('Simulated access denied')
   }
   Get-PrivilegedStoreHealth $fakeCommonData
  }
  if($deniedStatus.Code -ne 'UNKNOWN'){
   throw 'Unreadable privileged-store metadata was misreported as absent.'
  }
  Set-Content -LiteralPath $store -Value 'preserve existing file' -Encoding UTF8
  $beforeStore=[IO.File]::ReadAllBytes($store)
  $wrongObject=Get-PrivilegedStoreHealth $fakeCommonData
  $afterStore=[IO.File]::ReadAllBytes($store)
  if($wrongObject.Code -ne 'UNSAFE_PATH' -or
     ([Convert]::ToBase64String($beforeStore)) -cne ([Convert]::ToBase64String($afterStore))){
   throw 'Trust inspection changed or accepted an invalid store path.'
  }
  Remove-Item -LiteralPath $store -Force
  New-Item -ItemType Directory -Path $store -Force|Out-Null
  $directoryResult=Get-PrivilegedStoreHealth $fakeCommonData
  if($directoryResult.Code -notin @('ACL_UNVERIFIED','BROAD_WRITE_ACE','UNKNOWN')){
   throw ('Unexpected ACL inspection result: '+$directoryResult.Code)
  }
  if(@(Get-ChildItem -LiteralPath $store -Force).Count -ne 0){
   throw 'Trust inspection wrote to privileged-store test directory.'
  }
  # Model hostile and read-only ACEs without modifying the host ACL.
  # IdentityReference.Translate can fail on mocks; fallback SID/name must still
  # recognize broad principals, never silently turn write into safe status.
  $broadAcl=& {
   function Get-Acl {
    [CmdletBinding()]
    param([string]$LiteralPath)
    [pscustomobject]@{Access=@([pscustomobject]@{
     AccessControlType=[Security.AccessControl.AccessControlType]::Allow
     IdentityReference=[pscustomobject]@{Value='Everyone'}
     FileSystemRights=[Security.AccessControl.FileSystemRights]::Write
    })}
   }
   Get-PrivilegedStoreHealth $fakeCommonData
  }
  if($broadAcl.Code -ne 'BROAD_WRITE_ACE'){
   throw ('Mock Everyone Write ACE was not detected: '+$broadAcl.Code)
  }
  $readAcl=& {
   function Get-Acl {
    [CmdletBinding()]
    param([string]$LiteralPath)
    [pscustomobject]@{Access=@([pscustomobject]@{
     AccessControlType=[Security.AccessControl.AccessControlType]::Allow
     IdentityReference=[pscustomobject]@{Value='BUILTIN\Users'}
     FileSystemRights=[Security.AccessControl.FileSystemRights]::ReadAndExecute
    })}
   }
   Get-PrivilegedStoreHealth $fakeCommonData
  }
  if($readAcl.Code -ne 'ACL_UNVERIFIED'){
   throw ('Read-only broad ACE was misreported as writable or verified: '+$readAcl.Code)
  }
  Write-Host 'Privileged-store adversarial ACL mocks PASS: broad write is flagged and read-only is not assurance.'

  Write-Host 'Privileged store read-only diagnostics PASS: absent store, invalid object, ACL observation, zero writes.'


  # A broken file must not be silently repaired, overwritten, or treated as empty.
  $originalConfig=Get-Content -LiteralPath $ConfigPath -Raw
  try{
    $broken='{"domains": ["example.com", }'
    Set-Content -LiteralPath $ConfigPath -Value $broken -NoNewline -Encoding UTF8
    if((Get-ConfigHealth) -ne 'INVALID'){throw 'Corrupt JSON was misreported as valid'}
    $before=[IO.File]::ReadAllBytes($ConfigPath)
    $diagnostic=@(& $core -Action inspect -ConfigDir $testDir 3>&1)
    if(($diagnostic -join ' ') -notmatch 'Recovery inspection: CONFIG_INVALID'){
      throw 'Inspector did not identify malformed config.'
    }
    $after=[IO.File]::ReadAllBytes($ConfigPath)
    if(([Convert]::ToBase64String($before)) -cne ([Convert]::ToBase64String($after))){
      throw 'Read-only inspection modified the malformed configuration'
    }
  }finally {
    Set-Content -LiteralPath $ConfigPath -Value $originalConfig -NoNewline -Encoding UTF8
  }
  if((Get-ConfigHealth) -ne 'OK'){throw 'Valid configuration not recognized'}

  # Strict saved-list parity (d0c5bbe): list/add/remove must reject malformed
  # JSON, non-array domains and non-string entries exactly like the inspector,
  # and every rejected attempt must leave the original bytes untouched.
  try{
    $malformedConfigs=@(
      '{"domains": ["example.com", }',
      '{"domains":"single.example"}',
      '{"domains":{"name":"object.example"}}',
      '{"domains":123}',
      '{"domains":null}',
      '{}',
      '{"domains":["ok.example",123]}',
      '{"domains":["ok.example",["nested.example"]]}',
      '{"domains":["ok.example",true]}',
      '{"domains":["ok.example",null]}',
      '{"domains":["ok.example",{"name":"object.example"}]}'
    )
    foreach($malformed in $malformedConfigs){
      [IO.File]::WriteAllText($ConfigPath,$malformed,[Text.UTF8Encoding]::new($false))
      $expectedBytes=[IO.File]::ReadAllBytes($ConfigPath)
      if((Get-ConfigHealth) -ne 'INVALID'){throw ('Malformed config was misreported as valid: '+$malformed)}
      $actionCases=@(
        @{action='list';domain=''},
        @{action='add';domain='valid.example'},
        @{action='remove';domain='ok.example'},
        @{action='inspect';domain=''}
      )
      foreach($actionCase in $actionCases){
        if($actionCase.action -eq 'inspect'){
          $diagnostic=@(& $core -Action inspect -ConfigDir $testDir 3>&1)
          if(($diagnostic -join ' ') -notmatch 'Recovery inspection: CONFIG_INVALID'){
            throw ('Inspector did not report CONFIG_INVALID: '+$malformed)
          }
        }else{
          $rejected=$false
          try{
            if($actionCase.domain){& $core -Action $actionCase.action -Domain $actionCase.domain -ConfigDir $testDir | Out-Null}
            else{& $core -Action $actionCase.action -ConfigDir $testDir | Out-Null}
          }catch{$rejected=$true}
          if(-not $rejected){throw ('Malformed config was accepted by '+$actionCase.action+': '+$malformed)}
        }
        $currentBytes=[IO.File]::ReadAllBytes($ConfigPath)
        if(([Convert]::ToBase64String($expectedBytes)) -cne ([Convert]::ToBase64String($currentBytes))){
          throw ('Malformed configuration bytes were changed by '+$actionCase.action+': '+$malformed)
        }
      }
    }
    # Empty and single-domain arrays are valid and must keep working.
    [IO.File]::WriteAllText($ConfigPath,'{"domains":[]}',[Text.UTF8Encoding]::new($false))
    if((Get-ConfigHealth) -ne 'OK'){throw 'Empty domains array was misreported as invalid'}
    if(@(& $core -Action list -ConfigDir $testDir).Count -ne 0){throw 'Empty domains array did not list as empty'}
    [IO.File]::WriteAllText($ConfigPath,'{"domains":["single.example"]}',[Text.UTF8Encoding]::new($false))
    if((Get-ConfigHealth) -ne 'OK'){throw 'Single-domain array was misreported as invalid'}
    $single=@(& $core -Action list -ConfigDir $testDir)
    if($single.Count -ne 1 -or $single[0] -ne 'single.example'){throw 'Single-domain array did not list correctly'}
    & $core -Action add -Domain 'second.example' -ConfigDir $testDir | Out-Null
    $two=@(& $core -Action list -ConfigDir $testDir|Sort-Object)
    if(($two -join ',') -ne 'second.example,single.example'){throw 'Add after single-domain array lost or duplicated entries'}
  }finally{
    Set-Content -LiteralPath $ConfigPath -Value $originalConfig -NoNewline -Encoding UTF8
  }
  if((Get-ConfigHealth) -ne 'OK'){throw 'Valid configuration was not restored after strict-list tests'}
  Write-Host 'Strict saved-list validation PASS: malformed JSON, non-array domains, non-string entries rejected; original bytes preserved.'
  $foreignOwned=[pscustomobject]@{
    Name='other-portable-guid';Namespace=@('orphan.example');Comment='Selective-VPN-Bypass-owned';NameServers=@('192.0.2.53')
  }
  if(@(Get-UnattributedOwnedNrpt $null @($foreignOwned)).Count -ne 1){
    throw 'Unattributed owner-tagged policy was hidden without a journal'
  }
  if(@(Get-UnattributedOwnedNrpt ([pscustomobject]@{
    rules=@('known-guid');pendingRules=@()
  }) @($foreignOwned)).Count -ne 1){
    throw 'Unknown policy was treated as owned by this portable folder'
  }
  if(@(Get-UnattributedOwnedNrpt ([pscustomobject]@{
    rules=@('other-portable-guid');pendingRules=@()
  }) @($foreignOwned)).Count -ne 0){
    throw 'Journal-known policy was counted as unattributed'
  }
  # Reboot asymmetry diagnostic (read-only): persistent owner-tagged NRPT rules
  # without a matching ActiveStore /32 route must be flagged, never repaired.
  $asymOwnerId=[guid]::NewGuid().ToString('D')
  $asymOwnerTag='Selective-VPN-Bypass-owned:'+$asymOwnerId
  $asymOwned=[pscustomobject]@{Name='asym-owned';Namespace=@('example.org');Comment=$asymOwnerTag;NameServers=@('192.0.2.53')}
  $asymLegacy=[pscustomobject]@{Name='asym-legacy';Namespace=@('.example.org');Comment='Selective-VPN-Bypass-owned';NameServers=@('192.0.2.53')}
  $asymForeign=[pscustomobject]@{Name='asym-foreign';Namespace=@('example.net');Comment='Another-VPN';NameServers=@('192.0.2.53')}
  if(-not (Test-OwnerTaggedNrpt $asymOwned) -or -not (Test-OwnerTaggedNrpt $asymLegacy) -or (Test-OwnerTaggedNrpt $asymForeign)){
    throw 'Owner tag classification failed'
  }
  $asymRoute=[pscustomobject]@{DestinationPrefix='192.0.2.10/32';NextHop='192.0.2.1';InterfaceIndex=9;RouteMetric=1}
  $asymJournal=[ordered]@{
    version=8;ownerId=$asymOwnerId;wifiIndex=9;
    rules=@('asym-owned');
    ruleDetails=@(@{name='asym-owned';namespace='example.org';servers=@('192.0.2.53')});
    routes=@([pscustomobject]@{prefix='192.0.2.10/32';gateway='192.0.2.1'});
    pendingRoutes=@();pendingRules=@()
  }
  $dnsOnly=Get-RebootAsymmetry @($asymOwned) @() $asymJournal
  if($dnsOnly.Code -ne 'DNS_ONLY' -or $dnsOnly.OwnedNrpt -ne 1 -or $dnsOnly.MatchingRoutes -ne 0 -or -not $dnsOnly.Warning){
    throw ('Reboot asymmetry missed DNS-only state: '+$dnsOnly.Code)
  }
  $balanced=Get-RebootAsymmetry @($asymOwned) @($asymRoute) $asymJournal
  if($balanced.Code -ne 'BALANCED' -or $balanced.MatchingRoutes -ne 1 -or $balanced.Warning){
    throw ('Reboot asymmetry false positive on matched route: '+$balanced.Code)
  }
  $wrongRoute=[pscustomobject]@{DestinationPrefix='192.0.2.10/32';NextHop='192.0.2.254';InterfaceIndex=9;RouteMetric=1}
  $mismatched=Get-RebootAsymmetry @($asymOwned) @($wrongRoute) $asymJournal
  if($mismatched.Code -ne 'DNS_ONLY'){throw 'Unmanaged same-prefix route masked reboot asymmetry'}
  $routeOnly=Get-RebootAsymmetry @($asymForeign) @($asymRoute) $asymJournal
  if($routeOnly.Code -ne 'ROUTE_ONLY'){throw ('Reverse reboot asymmetry not detected: '+$routeOnly.Code)}
  $shapeMatched=Get-RebootAsymmetry @($asymLegacy) @($asymRoute) $null
  if($shapeMatched.Code -ne 'BALANCED'){throw 'Journal-less /32 candidate did not match'}
  $shapeMissing=Get-RebootAsymmetry @($asymLegacy) @(
    [pscustomobject]@{DestinationPrefix='0.0.0.0/0';NextHop='192.0.2.1';InterfaceIndex=9;RouteMetric=1},
    [pscustomobject]@{DestinationPrefix='203.0.113.0/24';NextHop='192.0.2.1';InterfaceIndex=9;RouteMetric=1}
  ) $null
  if($shapeMissing.Code -ne 'DNS_ONLY'){throw 'Journal-less asymmetry missed DNS-only state'}
  $clean=Get-RebootAsymmetry @($asymForeign) @() $null
  if($clean.Code -ne 'BALANCED' -or $clean.Warning){throw 'Clean snapshot was flagged as asymmetric'}
  Write-Host 'Reboot asymmetry diagnostic PASS: DNS-only, matched, mismatched gateway, reverse, journal-less, clean.'

  # Read-only inspect CLI must surface reboot asymmetry without mutating state.
  Save-Json $StatePath $asymJournal
  $stateBefore=[IO.File]::ReadAllBytes($StatePath)
  function Get-DnsClientNrptRule {
   [CmdletBinding()]
   param([string]$Name)
   return @($asymOwned)
  }
  function Get-NetRoute {
   [CmdletBinding()]
   param([int]$InterfaceIndex,[string]$AddressFamily)
   return @()
  }
  try{
    $asymOut=@(& $core -Action inspect -ConfigDir $testDir 3>&1)
    $asymText=$asymOut -join ' '
    if($asymText -notmatch 'Recovery inspection: REBOOT_ASYMMETRY'){
      throw ('Inspect CLI did not report reboot asymmetry: '+$asymText)
    }
    if($asymText -notmatch 'Reboot asymmetry check: DNS_ONLY'){
      throw ('Inspect CLI omitted asymmetry diagnostic line: '+$asymText)
    }
    $stateAfter=[IO.File]::ReadAllBytes($StatePath)
    if(([Convert]::ToBase64String($stateBefore)) -cne ([Convert]::ToBase64String($stateAfter))){
      throw 'Read-only inspect changed the recovery journal'
    }
  }finally{
    Remove-Item -LiteralPath $StatePath -Force -ErrorAction SilentlyContinue
  }
  Write-Host 'Reboot asymmetry inspect CLI PASS: REBOOT_ASYMMETRY reported, journal bytes preserved.'

  Write-Host 'Configuration and multi-portable diagnostics PASS: corrupted bytes preserved, unattributed owner tag signaled.'



  Write-Host "Empty defaults, domain/IP add, case normalization, persistence, remove and rejection PASS."
} finally {
  Remove-Item -LiteralPath $testDir -Recurse -Force -ErrorAction SilentlyContinue
}
