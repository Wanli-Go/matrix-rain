-- Lays out the installer window: the app on the left, Applications on the right, over dmg/background.tiff.
tell application "Finder" to tell disk "MatrixRain"
	open
	set current view of container window to icon view
	set toolbar visible of container window to false
	set statusbar visible of container window to false
	set bounds of container window to {200, 120, 760, 528}
	set o to icon view options of container window
	set arrangement of o to not arranged
	set icon size of o to 112
	set text size of o to 13
	set background picture of o to file ".background:background.tiff"
	set position of item "MatrixRain.app" of container window to {150, 180}
	set position of item "Applications" of container window to {410, 180}
	repeat with f in {".background", ".fseventsd", ".Trashes"}   -- out of sight, for Finders that show hidden files
		try
			set position of item f of container window to {900, 900}
		end try
	end repeat
	update without registering applications
	delay 1
	close
end tell
