-- SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
--
-- SPDX-License-Identifier: 0BSD OR CC0-1.0

-- Lists the role, description, and name of every element of the Dock's
-- interface, or the error reading each, to find the button that adds a
-- desktop
set output to ""
tell application "System Events"
	tell process "Dock"
		set elements to entire contents
		repeat with i from 1 to count of elements
			set element to item i of elements
			set fields to {}
			repeat with attributeName in {"AXRole", "AXDescription", "AXTitle"}
				try
					set end of fields to (value of attribute (contents of attributeName) of element) as text
				on error message
					set end of fields to "error: " & message
				end try
			end repeat
			set output to output & i & " | " & (item 1 of fields) & " | " & (item 2 of fields) & " | " & (item 3 of fields) & linefeed
		end repeat
	end tell
end tell
return output
