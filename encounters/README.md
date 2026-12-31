# Encounters

**English** · [简体中文](README.zh-CN.md) · [繁體中文](README.zh-TW.md) · [日本語](README.ja.md) · [Deutsch](README.de.md) · [Русский](README.ru.md) · [Back to MeltyCat](../README.md)

Open **Encounters…** from the menu bar on macOS or the tray icon on Windows. Each Encounter has its own switch.
Want to see one now? Click **Try** next to Paper Ball or Box. It plays once without changing the switch.

## Crab and Paper Ball

<table>
  <tr>
    <td align="center"><img src="../assets/preview-encounters.gif" width="380" alt="A crab freezes when the sleeping cat peeks, then runs away when the cat jumps up"><br>Crab · Uni</td>
    <td align="center"><img src="../assets/preview-paper-ball.gif" width="380" alt="A crumpled page bounces off a tabby’s head and rolls along the window ledge"><br>Paper Ball · Li Hua</td>
  </tr>
</table>

- **Crab** sneaks up on the sleeping cat. It freezes whenever the cat peeks. Once the cat spots it up close, the cat springs up and the crab bolts home. There’s no **Try** button for the crab. Wait for a nap or [connect Claude Code or Codex](#connect-claude-code-or-codex).
- **Paper Ball** drops a crumpled page on the cat’s head when you move a file to the Trash or Recycle Bin. You can use **Try** without throwing anything away.

Both are on from the start since v0.9.1. Switch off the ones you don’t want, and they stay off.

## Box

Box is on by default. A cardboard box sometimes arrives while the cat sleeps. If Crab is on too, the two take turns.
If it’s snowing, the cat shakes off the snow before either visitor arrives.

<p align="center"><img src="../assets/preview-box.gif" width="380" alt="A pointer drags a box past an orange tabby’s mouth, leaving three pairs of tooth marks"><br>Box · Orange Tabby</p>

1. Let the cat start chewing, then press and hold the box.
2. Slide it slowly past the cat’s mouth. If you miss a space, slide back and give the cat time to bite.
3. Release the box when every space has a pair of tooth marks. The next box is one space longer.

The first box has three spaces. A wide window leaves room for up to six. Fill the last box and let go to see what happens.

## Connect Claude Code or Codex

The crab can also visit while your AI works on a request. Ready-made adapters are available for **Claude Code on macOS**
and **Codex on Windows**. For the other two combinations, the [installation guide](GUIDE.md) explains how to adapt the examples.

1. In **Encounters…**, check that **Crab** is on and click **Copy Install Guide**.
2. Paste the guide into Claude Code or Codex and ask it to set up the connection. Review the proposed changes before approving them. You can also follow the guide by hand.
3. Start a new session and send a request. Check the Encounters window for the last signal. That tells you the connection is working even if the crab hasn’t appeared yet.

Turn off **Crab** to stop its visits. To remove the connection itself, follow the removal steps in the [installation guide](GUIDE.md) or ask your AI to do so.

[Illustrated crab guide](meltycat-encounters-en.png) · [中文图解](meltycat-encounters-zh.png)

## Import or make an Encounter

Drop a `.meltyencounter` file into **Encounters…**, open the file, or paste its contents into the window.
A new Encounter starts on. If an imported Encounter already has the same ID, you can confirm the update to replace it
and keep its switch setting. **Remove** deletes an imported Encounter.

To make your own, give [AI-GUIDE.md](AI-GUIDE.md) to an AI assistant and describe the scene you want.
For example, ask for a paper plane that glides past the cat when you throw a file away.
You can also study the [Paper Ball file](paper-ball/paper-ball.meltyencounter).

Imported scenes can move one drawn object and cue the cat’s reactions for up to 30 seconds. They start when you
trash a file or click **Try**. The crab’s AI connection and the box’s drag controls are built into MeltyCat.

## Privacy

- **Trash.** MeltyCat checks the item count only while an Encounter that uses it is enabled. It doesn’t read file names or contents.
- **AI connection.** The adapter writes a local status file per session while a request is running. It never saves prompts, file paths, file contents or tool names. MeltyCat reads the signal folder while Crab is enabled. The signals stay on your computer.
- **Imported Encounters.** These files contain data only. They can’t run code, read files or access the network.
