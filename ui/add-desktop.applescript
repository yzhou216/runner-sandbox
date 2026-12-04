-- SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
--
-- SPDX-License-Identifier: 0BSD OR CC0-1.0

-- Clicks the button that adds a desktop in Mission Control, which must be
-- open: first where macOS 13 and later put it, then wherever it is in the
-- Dock's interface
tell application "System Events"
	tell process "Dock"
		try
			click (first button whose description is "add desktop") of group 2 of group 1 of group 1
			return "clicked the add desktop button of the Spaces bar"
		end try
		set elements to entire contents
		repeat with i from 1 to count of elements
			set element to item i of elements
			try
				if (role of element) is "AXButton" and ((description of element) as text) contains "add desktop" then
					click element
					return "clicked element " & i
				end if
			end try
		end repeat
	end tell
end tell
error "no add desktop button among " & (count of elements) & " elements"
