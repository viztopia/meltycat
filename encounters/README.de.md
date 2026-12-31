# Begegnungen

[English](README.md) · [简体中文](README.zh-CN.md) · [繁體中文](README.zh-TW.md) · [日本語](README.ja.md) · **Deutsch** · [Русский](README.ru.md) · [Zurück zu MeltyCat](../i18n/README.de.md)

Öffne **Begegnungen…** über das Katzensymbol in der Menüleiste von macOS oder im Infobereich von Windows. Jede Begegnung hat ihren eigenen Schalter. Klicke neben dem Papierknäuel oder dem Karton auf **Try**, um die Begegnung einmal abzuspielen. Der Schalter bleibt dabei unverändert.

## Krabbe und Papierknäuel

<table>
  <tr>
    <td align="center"><img src="../assets/preview-encounters.gif" width="380" alt="Eine Krabbe schleicht sich an die schlafende schwarz-weiße Katze heran, hält beim ersten Blinzeln die Luft an und flitzt nach Hause, als die Katze aufspringt"><br>Krabbe · Uni</td>
    <td align="center"><img src="../assets/preview-paper-ball.gif" width="380" alt="Eine Datei landet im Papierkorb. Eine Papierkugel fällt einer getigerten Katze auf den Kopf, prallt ab und rollt am Fenster entlang."><br>Papierknäuel · Li Hua</td>
  </tr>
</table>

- **Krabbe.** Sie schleicht sich an die schlafende Katze heran und erstarrt jedes Mal, wenn die Katze ein Auge öffnet. Entdeckt die Katze die Krabbe direkt neben sich, springt sie auf und die Krabbe flitzt nach Hause. Für die Krabbe gibt es keine Schaltfläche **Try**. Warte auf ein Nickerchen oder [verbinde Claude Code oder Codex](#claude-code-oder-codex-verbinden).
- **Papierknäuel.** Verschiebst du eine Datei in den Papierkorb, fällt der Katze ein zerknülltes Blatt Papier auf den Kopf. Mit **Try** kannst du es ausprobieren, ohne etwas wegzuwerfen.

Seit Version 0.9.1 sind beide von Anfang an eingeschaltet. Was du nicht möchtest, schaltest du aus, und es bleibt aus.

## Karton

Der Karton ist standardmäßig eingeschaltet. Ab und zu kommt ein Karton vorbei, während die Katze schläft. Ist auch die Krabbe aktiviert, wechseln sich die beiden ab. Wenn es schneit, schüttelt die Katze zuerst den Schnee ab, bevor der Besuch eintrifft.

<p align="center"><img src="../assets/preview-box.gif" width="380" alt="Der Mauszeiger zieht einen Karton am Maul einer orange getigerten Katze vorbei. Sie beißt drei Paar Löcher hinein."><br>Am Karton knabbern · Orange getigerte Katze</p>

1. Warte, bis die Katze knabbert. Klicke dann auf den Karton und halte die Maustaste gedrückt.
2. Ziehe ihn langsam vor der Schnauze der Katze entlang. Ist noch ein Feld frei, ziehe den Karton zurück und gib der Katze Zeit zum Zubeißen.
3. Lass die Maustaste los, sobald jedes Feld zwei Zahnabdrücke hat. Der nächste Karton ist ein Feld länger.

Der erste Karton hat drei Felder. Auf einem breiten Fenster ist Platz für bis zu sechs. Fülle den letzten Karton und lass ihn los. Was passiert dann?

## Claude Code oder Codex verbinden

Die Krabbe kann auch vorbeikommen, während deine KI eine Anfrage bearbeitet. Fertige Adapter gibt es für **Claude Code unter macOS** und **Codex unter Windows**. Für die anderen beiden Kombinationen erklärt die [Installationsanleitung (Englisch)](GUIDE.md), wie du die Beispiele anpasst.

1. Prüfe unter **Begegnungen…**, ob die **Krabbe** eingeschaltet ist, und klicke auf **Installationsanleitung kopieren**.
2. Füge die Anleitung in Claude Code oder Codex ein und bitte die KI, die Verbindung einzurichten. Prüfe die vorgeschlagenen Änderungen, bevor du zustimmst. Du kannst die Schritte auch selbst ausführen.
3. Starte eine neue Sitzung und sende eine Anfrage. Im Fenster für Begegnungen siehst du, wann das letzte Signal eingegangen ist. Daran erkennst du, ob die Verbindung funktioniert, auch wenn die Krabbe noch nicht zu sehen ist.

Schalte die **Krabbe** aus, wenn sie nicht mehr kommen soll. Um die Verbindung ganz zu entfernen, folge den Schritten zum Entfernen in der [Installationsanleitung](GUIDE.md) oder bitte deine KI darum.

[Illustrierte Anleitung zur Krabbe (Englisch)](meltycat-encounters-en.png) · [Chinesische Fassung](meltycat-encounters-zh.png)

## Begegnungen importieren oder selbst gestalten

Ziehe eine `.meltyencounter`-Datei in das Fenster **Begegnungen…**, öffne die Datei oder füge ihren Inhalt ins Fenster ein. Eine neue Begegnung ist gleich eingeschaltet. Ist bereits eine Begegnung mit derselben ID importiert, kannst du die Aktualisierung bestätigen. Die Datei wird ersetzt und die Schalterstellung bleibt erhalten. Mit **Remove** löschst du eine importierte Begegnung.

Für eine eigene Begegnung gib deiner KI [AI-GUIDE.md](AI-GUIDE.md) und beschreibe die gewünschte Szene. Wie wäre es mit einem Papierflieger, der an der Katze vorbeigleitet, wenn du eine Datei wegwirfst? Du kannst dir auch die [Datei für das Papierknäuel](paper-ball/paper-ball.meltyencounter) ansehen.

Importierte Szenen können ein gezeichnetes Objekt bewegen und zu festgelegten Zeiten Reaktionen der Katze auslösen. Sie dauern höchstens 30 Sekunden und starten, wenn du eine Datei wegwirfst oder auf **Try** klickst. Die KI-Verbindung der Krabbe und das Ziehen des Kartons sind fest in MeltyCat eingebaut.

## Datenschutz

- **Papierkorb.** MeltyCat zählt die Einträge nur, wenn eine Begegnung eingeschaltet ist, die diese Zahl benötigt. Dateinamen und Inhalte werden nicht gelesen.
- **KI-Verbindung.** Während eine Anfrage läuft, schreibt der Adapter pro Sitzung eine lokale Statusdatei. Er speichert weder Prompts noch Dateipfade, Dateiinhalte oder Werkzeugnamen. MeltyCat liest den Signalordner nur bei aktivierter Krabbe. Die Signale bleiben auf deinem Computer.
- **Importierte Begegnungen.** Die Dateien enthalten nur Daten. Sie können keinen Code ausführen, keine Dateien lesen und nicht auf das Netzwerk zugreifen.
