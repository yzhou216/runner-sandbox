-- SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
--
-- SPDX-License-Identifier: 0BSD OR CC0-1.0

-- Clicks the button that adds a desktop in Mission Control, which must be
-- open, wherever it is in the Dock's interface
tell application "System Events"
	tell process "Dock"
		repeat with element in (entire contents)
			try
				if role of element is "AXButton" then
					set label to (description of element) as text
					if label contains "add desktop" or label contains "Add Desktop" then
						click element
						return "clicked " & label
					end if
				end if
			end try
		end repeat
	end tell
end tell
error "no add desktop button in the Dock's interface"
