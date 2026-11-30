---
title: Components
description: "Each kind of control the MENU Designer has, the line that creates it, and what EasyUO 1.6 does differently with it."
sidebar:
  order: 4
---

One section per kind of control in the palette. Each is created by one line, then given what that line
cannot carry (see [The inspector](/designer/inspector/#what-each-property-becomes)).

## Form

A window. [`menu Form`](/commands/menu/form/) creates it hidden, and EasyUO 1.6 makes its inside 10 pixels
larger than asked each way, so the designer then sets the exact size with `menu SetProp`. `form0`, the main
window, exists from the start: its sub sets it with [`menu Window`](/commands/menu/window/title/) lines and
shows it with [`menu Show`](/commands/menu/show/). See [Several forms](/designer/forms/).

## Panel

An area that groups controls: [`menu Panel`](/commands/menu/panel/). It takes the default colour when it is
created, has no border, and is often the colour of its form, so the canvas draws a thin frame around
it. Radio buttons in different panels belong to different groups.

## Group

A group box: [`menu Group`](/commands/menu/group/), a frame with a caption that holds controls as a panel
does. It is a Reforged addition: real EasyUO 1.6 ignores the line, and the palette marks it *Reforged
only*. Drop controls onto it as onto a panel. Their positions count from inside its frame, below its
caption, as the script counts them, so a control at 0, 0 sits under the caption. The caption is its
**Text**, in its own font and **Font colour**. **Colour** is the background inside it. Radio buttons in
different group boxes belong to different groups.

## Tabs

A tab control: [`menu Tabs`](/commands/menu/tabs/), several pages in one place, one shown at a time. It is
a Reforged addition, and the palette marks it *Reforged only*. A new one comes with one page.
- **Clicking a tab** on the canvas shows that page and selects it. Which page the canvas shows is the
  designer's own: it is not saved, and it is not a step that Undo takes back.
- **The page the script shows first** is its **Page** row in the inspector (the first page unless you
  pick another).
- **Tab position** puts the tabs at the top, bottom, left or right.
- **Font**, **Font size** and **Font style** are the tabs' captions'. **Colour** is the tab row's.
- Drop controls onto it and they go onto the page shown. The tab control itself holds only pages.

## Page

One page of a tab control: [`menu Page`](/commands/menu/page/), Reforged only. To add one, pick *page* in
the palette and click a tab control; the page goes at the end and is shown.
- **It fills its tab control,** so it has no position or size, and it is never dragged.
- **Its Text** is its tab's caption. **Visible** shows or hides its tab, and **Colour** is the background
  inside it.
- **The order of the tabs** is the order of the pages in the *Structure* tree: drag a page onto another
  to move it there.
- Radio buttons on different pages belong to different groups. Selecting a control on a page, on the
  canvas or in the tree, shows its page.

## Progress

A progress bar: [`menu Progress`](/commands/menu/progress/), Reforged only (the palette marks it so). It
is placed and sized like a button.
- **Min** and **Max** are the ends of its range, 0 and 100 as created. The inspector refuses a Min above
  Max, or a Max below Min.
- **Position** is how far it is filled, between Min and Max. A range that shrinks past it moves it along.
- **Colour** is its background, and **Bar colour** its filled part.
- **Smooth** fills it as one solid bar instead of blocks.

## Status

A status bar: [`menu Status`](/commands/menu/status/), Reforged only. Pick *status* in the palette and click
anywhere on a form, a panel on it too: the bar goes at the bottom of that form. A form has one at most, so
a second click on the same form places nothing, and the status line says why.
- **It sits below the form's space:** the form's Height (inside) is the space above the bar, and the form
  on the canvas, like the window in the script, is taller by the bar. Resizing the form changes that space;
  the bar stays at the bottom.
- **It has no position or size,** so it is never dragged, nudged or aligned. A bigger font makes it taller.
- **Its Text** is what it says. **Colour**, **Font**, **Font size** and **Font style** show; Windows draws
  its text in the system's colour, so it has no Font colour, and no Enabled.
- **Parent** moves it to another form, one without a status bar; in the *Structure* tree, drag it onto
  that form.

## Item

An item of a form's menu bar, of a popup, or under another item: [`menu Item`](/commands/menu/item/),
Reforged only. Items are not on the palette. Select the form and press **…** on its *Menu bar* row, or select
a popup and press **…** on its *Items* row. That opens the Items dialog:
- a tree of the items with their sub-items;
- **Add item**, **Add sub-item**, **Add separator**, **Delete**, **Up** and **Down**;
- the selected item's **Name**, **Text** (`&` before a letter makes it the item's Alt key, `-` alone is a
  separator), **Checked** and **Enabled**.

OK puts it all in as one step, which **Undo** takes back; it refuses a name that something else has.

The canvas draws the form's menu bar under its title bar, and the form's inside starts below it, as in the
window. Like the window, it underlines an item's Alt key only when Windows' "underline access keys"
setting is on. A click on an item there selects it. An item has no position or size, and it is never dragged.
Selected in the *Structure* tree or on the bar, it has Text, Checked, Enabled and Visible rows.

## Popup

A popup menu: [`menu Popup`](/commands/menu/popup/), Reforged only. Pick *popup* in the palette and click
the form: it belongs to that form, and the *Structure* tree lists it with its items. It is not on the
canvas. Its *Items* row opens the Items dialog.

To attach it, pick it on the *Popup* row of a control or of the form. The list offers only the popups of
the same form. In the script, the popups and their items come after the form's controls, and the
attaching lines last.

## Text

A label: [`menu Text`](/commands/menu/text/). It fits itself to its words, and `$` in its text is a line
break. A right-aligned text keeps its right edge when it fits itself, so its creating line would put its
right edge at `x`: the designer places it with `menu SetProp ... left` instead. A text can have a fixed
size.

## Button

[`menu Button`](/commands/menu/button/). A click puts its name in [`#MenuButton`](/variables/menubutton/).
`$` in its text stays a `$`.

## Edit

A one-line text field: [`menu Edit`](/commands/menu/edit/). Its creating line has no height: the height
comes from the font, unless you fix it.

## Memo

A text field of several lines: [`menu Memo`](/commands/menu/memo/). It is a Reforged addition: real EasyUO
1.6 ignores the line, so a script with a memo shows it only in EasyUO Reforged. The palette marks it
*Reforged only*. **Scroll bars** picks none, horizontal, vertical or both (the default), and **Word wrap**
breaks long lines at the right edge instead of scrolling sideways; the designer writes them with
[`menu SetProp`](/commands/menu/setprop/) when they differ from the default. A memo that wraps has no
horizontal bar.

## Check

A check box: [`menu Check`](/commands/menu/check/). **Text side** puts the text left or right of the box.
EasyUO 1.6 swaps the default alignment for check boxes (right puts the text on the left), and the designer
writes what gives the side you chose.

## Radio

A radio button: [`menu Radio`](/commands/menu/radio/). Radio buttons in the same form, panel or group
box are one group: checking one unchecks the others, in the designer as in the script.

## Combo

A drop-down list: [`menu Combo Create`](/commands/menu/combo/), then one `add` per item and a `select`.
Its height comes from the font unless you fix it.

## List

A list box: [`menu List Create`](/commands/menu/list/), then `add` and `select`.

## Image

A picture: [`menu Image Create`](/commands/menu/image/create/) and the drawing lines (`line`, `ellipse`,
`rectangle`, `pix`, `floodfill`, `file`). **Stretched** shows the picture at another size with
[`menu Image Pos`](/commands/menu/image/pos/). A `file` drawing needs the file name as one word without
spaces; the canvas shows the picture when it finds the file.

## Shape

A rectangle, a circle or an ellipse: [`menu Shape`](/commands/menu/shape/), which EasyUO 1.6 draws as an
image. The circle (1), the square (5) and *nothing* (6) are kept square: 1.6 would shrink the longer side.
The line is solid or absent and the fill solid or absent; 1.6 has no dashed lines, hatched fills or rounded
corners.
