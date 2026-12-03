-- SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
--
-- SPDX-License-Identifier: 0BSD OR CC0-1.0

-- Lists the role, description, and name of every element of the Dock's
-- interface, to find the button that adds a desktop
set output to ""
tell application "System Events"
	tell process "Dock"
		repeat with element in (entire contents)
			set fields to {"?", "?", "?"}
			try
				set item 1 of fields to (role of element) as text
			end try
			try
				set item 2 of fields to (description of element) as text
			end try
			try
				set item 3 of fields to (name of element) as text
			end try
			set output to output & (item 1 of fields) & " | " & (item 2 of fields) & " | " & (item 3 of fields) & linefeed
		end repeat
	end tell
end tell
return output
