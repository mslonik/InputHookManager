# InputHookManager

A small helper program for Windows. It reads the keyboard **once** for several programs which correct or replace typed text, so they do not disturb each other.

It is used by three programs, together or each of them alone:

| Program | What it does |
| :--- | :--- |
| [Hotstrings](https://github.com/mslonik/Hotstrings) | Replaces abbreviations with full texts. |
| [ShiftFunctions](https://github.com/mslonik/ShiftFunctions) | *Shift* pressed after a letter gives a diacritic, *Shift* pressed before it gives a capital letter. |
| [KeyboardAndMouseStats](https://github.com/mslonik/KeyboardAndMouseStats) | Counts how often each key is pressed. It only watches. |

You do not have to download, install or start it: it is a part of these programs and starts together with them.

- [Questions and answers](#questions-and-answers)
- [How it works](#how-it-works)
- [What happens if something goes wrong](#what-happens-if-something-goes-wrong)
- [For authors of other programs](#for-authors-of-other-programs)
- [Tests](#tests)

## Questions and answers

**Why does it have no icon?** There is nothing to set in it. You can see it in the *Task Manager*: as *AutoHotkey*, or under the name of the program which started it. It displays a message only if something goes wrong.

**When does it start and close?** It starts with the first program which needs it, and closes 5 seconds after the last one.

**Does it save what I type?** No. It keeps only keys which are not handled yet, usually for less than a millisecond. Nothing is saved, and nothing is sent anywhere except to connected programs on the same computer.

**Can it block my keyboard?** Each key goes directly to your program, and only then the text is corrected if necessary. Keys are held back only when a text is being replaced, when a menu is displayed, or when the next letter has to be changed before it appears. *Tab* and *Enter* are also held back for a moment if they may end a triggerstring, because they do more than a character: *Tab* moves to the next field and *Enter* sends a message (*Shift* tapped in *ShiftFunctions*). If the program which does it stops working, held keys are released after 3 seconds at the latest.

## How it works

Without it, each program reads the keyboard on its own. The result depends on the order in which the programs were started, and two of them can write at the same time.

```
      keyboard
         |
  InputHookManager  <-->  1. ShiftFunctions, 2. Hotstrings, ...  (asked in fixed order)
         |         --->  KeyboardAndMouseStats                   (only watches)
       screen
```

1. You press a key. It appears on the screen at once.
2. *InputHookManager* asks connected programs, one after another: *is there anything to do?*
3. Usually the answer is *nothing*. The whole question takes about 0.1 ms.
4. If a program wants to replace a text, *InputHookManager* erases the old text, writes the new one, and holds back what you type in the meantime. Then it writes the held keys in the right order.
5. The next program sees the changed text. If *ShiftFunctions* changes `s` into `ś`, *Hotstrings* gets *Backspace* and `ś`, as if you had typed it yourself.
6. Programs which only watch get a message about each released key. They are never asked, so typing does not wait for them, and they do not get characters.

## What happens if something goes wrong

| Situation | Result |
| :--- | :--- |
| A program is busy for a moment | Typing goes on, and the program gets the keys later. If a text has to be replaced, everything typed after it is erased and written again. |
| A program holds the next letter, *Tab* or *Enter* and does not answer | The key works after 0.1 to 1 s, the next ones without waiting. |
| It does not answer for 5 s | It is not asked any more and a message is displayed. When the program answers again, the message disappears and everything works as before. |
| It stops working or is closed in the middle of a replacement | Held keys appear on the screen: at once if it was closed, after 3 s if it hangs. |
| *InputHookManager* is closed | Typing works. The connected program starts it again within about 1 s. |
| *InputHookManager* hangs | The connected program closes it and starts a new one, after about 6 s. |
| Windows removes the keyboard hook, e.g. after sleep | It is noticed and installed again. |

**Rights:** all programs have to run with the same rights. If *Hotstrings* runs as administrator and *InputHookManager* does not (or the other way round), Windows does not let them talk to each other, and a message is displayed.

## For authors of other programs

Requirements: Windows 10 or later, [AutoHotkey](https://www.autohotkey.com/) 2.0 or later. Copy *InputHookManager.ahk* and *InputHookClient.ahk* to one folder of your project. This example replaces `btw` with *by the way*:

```autohotkey
#Requires AutoHotkey v2.0
#Include InputHookClient.ahk
Persistent()
Typed := ""
Client := T_InputHookClient("My program", 3, {Char: OnChar, Forget: OnForget})
OnExit((*) => Client.Close())
Client.Connect()

OnChar(Char, IsMenu)
{
	global Typed .= Char
	if (SubStr(Typed, -3) != "btw")
		return
	if (Client.Begin(3) = 1)	;erase 3 characters, hold keys back
		Client.Write("by the way"), Client.End()
	Typed := ""
}

OnForget()	;mouse click, another window: the cursor is somewhere else
{
	global Typed := ""
}
```

`T_InputHookClient(Name, Position, Functions, Level := 1)`: programs with a lower *Position* are asked first (*ShiftFunctions* has 1, *Hotstrings* has 2). *Position* 0 means that the program only watches, see below. Texts sent by other scripts with a *SendLevel* lower than *Level* are ignored. If several programs are connected, the lowest *Level* is used.

**A program which only watches** (*Position* 0, from version 1.3.0) gets `KeyUp(Vk, Sc)` for each released key, also for keys which are held back or erased. It gets no characters and does not answer anything. It has its own *Level*: with 5 or more it sees only keys pressed by the user, not texts written by *Hotstrings*. Example:

```autohotkey
Count := 0
Client := T_InputHookClient("My counter", 0, {KeyUp: OnKeyUp}, 5)
OnExit((*) => Client.Close()), Client.Connect()

OnKeyUp(Vk, Sc)
{
	global Count += 1
}
```

Functions called by the client; you can leave out those which you do not need:

| Function | When |
| :--- | :--- |
| `Char(Char, IsMenu)` | A character was typed. `IsMenu` is true if it was blocked, because your menu is displayed. |
| `KeyDown(Vk, Sc, IsPhysical)` | *Backspace*, left or right *Shift*, arrows, *Home*, *End*, *Page Up*, *Page Down*, *Insert*, *Delete* or *Esc* was pressed. |
| `KeyUp(Vk, Sc)` | *Backspace* or *Shift* was released. |
| `Forget()` | Mouse click or change of the active window. |
| `HookChanged()` | *InputHookManager* has just installed its keyboard hook (time: `Client.HookTime`). |
| `Lost()` | *InputHookManager* was closed. It will be started again automatically. |
| `Problem(Text)` | It cannot be started, or it runs with other rights. |

Methods of the client:

| Method | What it does |
| :--- | :--- |
| `Connect(Time := 5000)` | Starts *InputHookManager* if necessary and connects. Returns true if it is ready. |
| `Prepare()` | Optional: starts it earlier, when your program is still loading its data. |
| `Answer()` | *Nothing to do.* It is sent automatically when `Char` ends. Call it earlier if your function continues with something slow. |
| `Begin(Back := 0)` | Erases *Back* characters and holds keys back. Returns 1 = done, 2 = refused, because the cursor was moved or your program did not answer for 5 s, 0 = *InputHookManager* is not running. |
| `Write(Text, Mode := "Input", Level := 0)` | Writes a text, in the same format as the command `Send`. *Mode*: Input, Event, Play or CapsLock. |
| `End()` | The replacement is ready, held keys are released. |
| `Change(Back, Text, Keys := "")` | *Begin*, *Write* and *End* in one order, for short corrections. Only as an answer to `Char`, or to `KeyUp` of *Shift* after `WatchKeys()`. *Back* last characters, including the present one, are replaced with *Text*. The next programs see it as if it had been typed. *Keys*: what has to be pressed if it is different from *Text*, e.g. `+{Enter}`. Returns 1 = done, 2 = refused, because something else was typed or the cursor was moved. |
| `Catch(IsOn)` | The next character is held back until your program answers, so it can be changed before it is displayed. |
| `CatchKeys(IsOn)` | *Tab* and *Enter* (without *Ctrl*, *Alt*, *Shift*, *Win*) are held back until your program answers. Switch it on only as long as the typed text together with one of them is a triggerstring. From version 1.2.0. |
| `WatchKeys(OutLevel := 0)` | `KeyDown` and `KeyUp` are called for all keys. *OutLevel* is the *SendLevel* of `Change()`. |
| `T_InputHookClient.IsUsedBy(Hwnd)` | True if another AutoHotkey program with this main window uses *InputHookManager*. |
| `T_InputHookClient.MakeFirst()` | For a program which is not connected and has its own keyboard hook, to be called after its start: *InputHookManager* gets each key before it. |
| `Menu(IsOpen)` | Your menu is displayed: characters are blocked and come to `Char` one by one, until `Begin()` or `End()`. `IsOpen` is a function which returns true as long as the menu is displayed. |
| `IsPaused` | Set it to true to ignore the keyboard for some time. |
| `Close()` | Disconnects. |

If you compile your program, add this line to the main script, so the .exe file contains *InputHookManager*, too:

```autohotkey
;@Ahk2Exe-AddResource InputHookManager.ahk, INPUTHOOKMANAGER.AHK
```

## Tests

`tests\RunAll.ps1` runs all automatic tests:

- *Test_Manager.ahk*: logic, with a simulated keyboard and screen.
- *Test_Connection.ahk*: two separate programs and real messages of Windows. The keyboard is simulated, no key is really pressed.

## License

[MIT](LICENSE)
