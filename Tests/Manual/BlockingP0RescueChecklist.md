# FolderSwing Blocking P0 Rescue Checklist

Use this focused checklist for the blocker-rescue pass only.

Date: __________
Machine: __________
macOS: __________
Build / commit: __________
Tester: __________

## 1. Accessibility contract

- [ ] Launch FolderSwing from a fresh or reset Accessibility state
- [ ] App triggers the supported Accessibility prompt path
- [ ] If prompt path is insufficient, `Permission Guide` offers the Accessibility settings fallback
- [ ] After granting Accessibility and returning to the app, `Refresh Permissions` updates state without restart
- [ ] Reduced mode is **not** treated as success for this blocker

Notes:
- ________________________________________________
- ________________________________________________

## 2. Finder Automation contract

- [ ] Launch FolderSwing from a fresh or reset Finder Automation state
- [ ] App triggers the Finder Automation prompt path when Finder context is needed
- [ ] If prompt path is insufficient, `Permission Guide` offers the privacy/settings fallback
- [ ] After granting Finder Automation and returning to the app, `Refresh Permissions` updates state without restart
- [ ] If Finder Automation remains unavailable, the app clearly shows reduced mode rather than pretending success

Notes:
- ________________________________________________
- ________________________________________________

## 3. Menu bar icon contract

- [ ] Status item appears as an icon-only control, not the `FolderSwing` text title
- [ ] Menu still shows permission state
- [ ] Menu still shows dialog flow state
- [ ] Menu still shows recommendation count
- [ ] `Refresh Permissions`, `Permission Guide`, and `Preview Overlay` remain available

Notes:
- ________________________________________________
- ________________________________________________

## 4. Overlay alignment + interaction contract

Validate with a standard Open / Save / Choose Directory dialog.

- [ ] Overlay appears anchored near the host dialog with no obvious offset
- [ ] Overlay remains non-activating / host dialog focus is retained
- [ ] Clicking a recommendation is the minimum guaranteed interaction path
- [ ] Overlay repositions when the dialog moves
- [ ] Overlay hides when the dialog closes
- [ ] If there is not enough space below the dialog, overlay flips/clamps into visible space

Notes:
- ________________________________________________
- ________________________________________________

## 5. Evidence to attach before shutdown

- [ ] `swift build` result captured
- [ ] `swift test` result captured
- [ ] Any focused runtime/layout test output captured
- [ ] Manual notes for Accessibility recovery attached
- [ ] Manual notes for Finder Automation recovery attached
- [ ] Manual notes for icon display + overlay focus/alignment attached
