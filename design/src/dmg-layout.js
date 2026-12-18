// Geometry of the OpenSkydive disk-image window, in points. The background art (design/src/dmg-background.js) and
// the appdmg specification (app/dmg-spec.js) both read it, so the arrow always runs between the two icons.
export const DMG = {
  width: 660,
  height: 420,
  // Finder counts the window origin from the bottom-left of the screen: 300 keeps it clear of the Dock and, on an
  // 800 pt tall screen, below the menu bar.
  position: { x: 200, y: 300 },
  iconSize: 128,
  app: { x: 170, y: 214 },
  applications: { x: 490, y: 214 },
};
