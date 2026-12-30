/*
	Purpose:	Another connected program for Test_Connection.ahk. After the character "k" it begins a replacement and is closed at once, as after an error.
	Parameters:	title of the manager; "rights": the program is closed with the code 42 as soon as it has to tell the user about different rights
	License:	MIT, see LICENSE.
*/
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
#Warn All, StdOut
#Include ..\InputHookClient.ahk
SetTimer(() => ExitApp(), -20000)
T_InputHookClient.Title := A_Args[1]
None(*) => 0
OnChar(Char, *) => Char = "k" ? (Client.Begin(1), ProcessClose(ProcessExist())) : 0
Client := T_InputHookClient("Second", 1, {Char: OnChar, KeyDown: None, KeyUp: None, Forget: None, Lost: None, HookChanged: None, Problem: OnProblem})
OnProblem(Text) => A_Args.Length > 1 and InStr(Text, "same rights") ? ExitApp(42) : 0
Client.Connect()
