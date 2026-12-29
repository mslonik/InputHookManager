/*
	Purpose:	Runner of unit tests. Each test file defines functions Test_*. Results go to standard output, exit code = number of failed tests.
	License:	MIT, see LICENSE.
*/
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
#Warn All, StdOut
global T_IsTest := true
OnError(T_OnError)	;without it an error displays a window and the test never ends

T_Out(Text) => FileAppend(Text "`n", "*", "UTF-8")

T_OnError(Err, *)
{
	T_Out("ERROR " Err.Message " (" Err.Extra ") " Err.File ":" Err.Line)
	ExitApp(99)
}

T_Equal(Actual, Expected, What := "")
{
	if (!(String(Actual) == String(Expected)))
		throw Error((What = "" ? "" : What ": ") "expected [" Expected "], got [" Actual "]", -1)
}

T_Until(Fn, Time := 5000)	;waits until Fn() is true
{
	local End := A_TickCount + Time
	while (!Fn())
	{
		if (A_TickCount > End)
			return false
		Sleep(10)
	}
	return true
}

T_RunAll()
{
	local Pos := 1, M, Failed := 0, Count := 0, Source := FileRead(A_ScriptFullPath, "UTF-8"), Start
	while (Pos := RegExMatch(Source, "m)^(Test_\w+)\(\)", &M, Pos))
	{
		Pos += M.Len, Count++, Start := A_TickCount
		try
		{
			%M[1]%()
			T_Out("ok    " M[1] " (" A_TickCount - Start " ms)")
		}
		catch as Err
			Failed++, T_Out("FAIL  " M[1] ": " Err.Message " (" Err.Extra ") line " Err.Line)
	}
	T_Out(A_ScriptName ": " Count - Failed " of " Count " passed")
	ExitApp(Failed)
}
