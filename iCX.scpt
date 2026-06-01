--iCX
--API-based rename for Apple devices in Fleet (fleetdm.com).
--Based on iCX, previously released on @mactivate.

--URL to your Fleet instance.
set fleetURL to "https://my-fleet-instance.sample.replace.me"

--Replace == below with token for an API-only user with permissions to "Run MDM command" and "Get host by identifier".
set bearerToken to "=="

--Placeholder values for defaults, if any.
set targetSerial to ""
set fleetDeviceNewName to ""

--tripleDouble is a subroutine to fix URL formatting issues.
on tripleDouble(incomingURL)
	set incomingURL to (do shell script "echo " & quoted form of incomingURL & " | sed s/[^[:alnum:]%/:+._-]//g | xargs")
	set URLPrepend to "https://"
	if incomingURL does not contain URLPrepend then
		if incomingURL does not contain "http://" then
			if incomingURL does not contain "." then
				display dialog "Invalid URL"
			end if
			set outgoingURL to URLPrepend & incomingURL
		end if
	else
		set AppleScript's text item delimiters to "//"
		set outgoingURL to URLPrepend & (text item 2 of incomingURL)
		set AppleScript's text item delimiters to ""
	end if
	if outgoingURL ends with "/" then
		set endCharNum to ((count characters of outgoingURL) - 1)
		set outgoingURL to characters 1 through endCharNum of outgoingURL as string
	end if
	return outgoingURL as string
end tripleDouble

set fleetURL to tripleDouble(fleetURL)

--Subroutine to look up Fleet's device UUID from a serial number.
on fleetSNtoUUID(serialNumberIn, fleetURLIn, bearerTokenIn)
	set uuidSet to (do shell script ("curl -H 'Accept: application/json' -H 'Authorization: Bearer " & bearerTokenIn & "' " & fleetURLIn & "/api/v1/fleet/hosts/identifier/" & serialNumberIn & " | grep -m 1 'uuid' | awk '{print $NF}' | tr -d '\\\",'"))
	if uuidSet is not "" then
		return uuidSet
	else
		error "UUID lookup failed for " & serialNumberIn & "."
	end if
end fleetSNtoUUID

--Basic checks for inputting serial number via dialog.
set validationFlag to 0
repeat until validationFlag is 1
	set inputAll to (display dialog "Please scan or enter the serial number for the device to be renamed." default answer targetSerial buttons {"Cancel", "OK"} default button "OK" with icon 1)
	set serialIn to text returned of inputAll
	--Basic validation and error handling for invalid length strings.
	if (count serialIn) is greater than 9 then
		if (count serialIn) is less than 16 then
			set serialIn to (do shell script "echo " & quoted form of serialIn & " | sed \"s/['\\/ ]*//g\" | tr \"[a-z]\" \"[A-Z]\"")
			if serialIn begins with "S" then
				set targetSerial to (characters 2 through end of serialIn)
				set targetSerial to serialIn as string
			else
				set targetSerial to serialIn
			end if
			set validationFlag to 1
		end if
	end if
end repeat



set fleetDeviceNewName to text returned of (display dialog "Please scan or enter the new name for " & targetSerial & "." default answer fleetDeviceNewName buttons {"Cancel", "OK"} default button "OK" with icon 1)


--Fleet uses an MDM command for renaming devices, which works quickly through APNs.
set fleetXMLRename to "<?xml version=\"1.0\" encoding=\"UTF-8\"?>
<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">
<plist version=\"1.0\">
<dict>
  <key>Command</key>
  <dict>
    <key>RequestType</key><string>Settings</string>
    <key>Settings</key>
    <array>
      <dict>
        <key>Item</key><string>DeviceName</string>
        <key>DeviceName</key><string>" & fleetDeviceNewName & "</string>
      </dict>
    </array>
  </dict>
  <key>CommandUUID</key><string>" & (do shell script "uuidgen") & "</string>
</dict>
</plist>"

set deviceUUID to fleetSNtoUUID(targetSerial, fleetURL, bearerToken)

set fleetXML64 to (do shell script "printf '" & fleetXMLRename & "' | base64 | tr -d '\\
'")

set fleetData64 to "{\"command\":\"" & fleetXML64 & "\",\"host_uuids\": [\"" & deviceUUID & "\"]}"

set deviceRenameResponse to do shell script ("curl -X POST -H 'Content-type: application/json' -H 'Authorization: Bearer " & bearerToken & "'  -d '" & fleetData64 & "' " & fleetURL & "/api/v1/fleet/commands/run")
if deviceRenameResponse contains "command_uuid" then
	set fleetCommandID to do shell script " echo '" & deviceRenameResponse & "' | grep -m 1 'uuid' | awk '{print $3}' | tr -d '\\\",'"
	display notification "Rename successfully sent for " & targetSerial & ": " & fleetDeviceNewName & " (command ID: " & fleetCommandID & ")"
else
	display dialog "An error occurred communicating with the Fleet API. " & targetSerial & " has not been renamed to " & fleetDeviceNewName & "."
end if
