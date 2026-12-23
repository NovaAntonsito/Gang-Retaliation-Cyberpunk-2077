# Translating Gang Retaliation

This kit is for people who want to translate Gang Retaliation. **It's not a mod: don't install it.** Unfinished files in the game folder stop every script mod from loading.

A translation is its own small mod. Gang Retaliation finds it by itself, whatever the load order, and several languages can be installed side by side. **Needs Gang Retaliation 1.7.6 or newer.** With an older version, or without Gang Retaliation, the translation simply switches itself off.

## How to make one

1. Take the file for your language. It already has the right language code, and all the English text: menus, settings, messages, phone texts, bounty quests and Nemesis nicknames.
2. Near the top, replace `<YOUR_NAME>` with your own name (letters, digits and `_` only). The file won't work until you do. **This matters:** if two installed translations have the same name there, no script mod loads at all.
3. Translate the **second** text on each line. Never change the first one, it's the key:
   ```swift
   this.Text("GR-MenuButton", "NEMESES");
   ```
4. Save it as UTF-8. To test it, put just that file in the game folder under `r6/scripts/<your mod's name>/`, set the game's interface language, and restart the game.
5. To release it, zip it with that same folder path (`r6/scripts/<your mod's name>/`) and list Gang Retaliation as a requirement.

You can delete lines you haven't translated. They show in English, and so does any new text we add later.

## Keep these as they are

- `%s`, `%d`, `%.1f`, `%%`: filled in by the mod. Keep the same ones **in the same order**. If your word order differs, rephrase the sentence around them.
- `{0}`, `{name}` and other words in braces: filled in by the mod. These can go anywhere in the sentence.
- `\n` is a line break and `\"` is a quote mark.
- `\n\u{a0}` at the end of the gang phone texts: this leaves room for the sender's signature.

## Nicknames

Nicknames use the key `GR-Title-` plus the English nickname. If a nickname needs a different form for women, add a second line ending in `-F`:

```swift
this.Text("GR-Title-the Heir", "el Heredero");
this.Text("GR-Title-the Heir-F", "la Heredera");
```

## More than one translation installed

- **Different languages:** no problem. Only the one matching the game's interface language is used.
- **Two for the same language:** only one of them is used, and which one isn't guaranteed. They are not mixed. Players should install just one per language.

## Names

- **Gangs:** `GR-Gangs-...` is the plural used inside sentences ("the Tyger Claws"), `GR-Gang-...` is one member. `GR-GangsQuest-Scavengers` is only used in quest texts.
- **Fixers and districts:** nothing to do, they come from the game's own translation. Only the two headings "Eastern Badlands" and "Southern Badlands" are ours (`GR-Region-...`).
- **Nemesis names** can't be translated.

History entries and phone signatures written before you switched language keep their old names.

## Keep it short

Trait names on the Nemesis cards (`GR-TraitShort-...`) have little room. Long ones move to a second line, but shorter is better.

## Languages

There is a file for every language the game offers besides English and Spanish, which are built into Gang Retaliation. The game can't select any other language, so those can't be added.
