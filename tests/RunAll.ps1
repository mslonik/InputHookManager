# Runs all test files at the same time. Exit code: number of files with errors, 0 = everything passed.
$Ahk = "$env:ProgramFiles\AutoHotkey\v2\AutoHotkey64.exe"; $Failed = 0
$Jobs = foreach ($File in Get-ChildItem "$PSScriptRoot\Test_*.ahk") {
	$Info = New-Object Diagnostics.ProcessStartInfo $Ahk, "/ErrorStdOut=utf-8 `"$($File.FullName)`""
	$Info.UseShellExecute = $false; $Info.RedirectStandardOutput = $true; $Info.RedirectStandardError = $true
	$Info.StandardOutputEncoding = [Text.Encoding]::UTF8; $Info.StandardErrorEncoding = [Text.Encoding]::UTF8
	$Process = [Diagnostics.Process]::Start($Info)
	[pscustomobject]@{ Name = $File.Name; Process = $Process; Out = $Process.StandardOutput.ReadToEndAsync(); Err = $Process.StandardError.ReadToEndAsync() }
}
foreach ($Job in $Jobs) {
	$InTime = $Job.Process.WaitForExit(70000)
	if (-not $InTime) { $Job.Process.Kill(); $Job.Process.WaitForExit() }
	"=== $($Job.Name)"; $Job.Out.Result; $Job.Err.Result
	if (-not $InTime) { 'TIME LIMIT EXCEEDED' }
	if (-not $InTime -or $Job.Process.ExitCode) { $Failed++ }
}
if ($Failed) { "$Failed test file(s) FAILED" } else { 'All test files passed' }
exit $Failed
