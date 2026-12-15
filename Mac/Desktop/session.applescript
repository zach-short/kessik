-- Compile with the read-only state handlers from apple.applescript.
-- The caller makes a private directory and a new synthetic document.
use framework "AppKit"
use scripting additions

on openDocument(fileName, appID)
    set workspace to current application's NSWorkspace's sharedWorkspace()
    set bundleURL to workspace's URLForApplicationWithBundleIdentifier:appID
    if bundleURL is missing value then error "App unavailable"
    set targetURL to current application's NSURL's fileURLWithPath:fileName
    set options to current application's NSWorkspaceOpenConfiguration's configuration()
    options's setActivates:false
    options's setAddsToRecentItems:false
    workspace's openURLs:{targetURL} withApplicationAtURL:bundleURL configuration:options completionHandler:(missing value)
end openDocument

on run argv
    if (count argv) = 3 then return my operate(argv)
    if (count argv) is not 1 then error "Expected a private work directory"
    return my serve(item 1 of argv)
end run

on serve(base)
    set seq to 1
    repeat
        set ticket to base & "/request-" & seq
        repeat 12000 times
            set raw to current application's NSString's stringWithContentsOfFile:ticket encoding:4 |error|:(missing value)
            if raw is not missing value then exit repeat
            delay 0.005
        end repeat
        if raw is missing value then error "Session idle"
        if raw as text is "done" then return
        set {appName, jobName, leafName} to my splitItems(raw as text, tab)
        if jobName is "" or jobName contains "/" or jobName starts with "." then error "Invalid directory"
        if leafName contains "/" or leafName does not start with "Reach-" then error "Invalid document"
        set exchangePath to base & "/" & jobName
        set answer to my operate({appName, exchangePath & "/" & leafName, exchangePath})
        my persist(answer, exchangePath & "/result.txt")
        set seq to seq + 1
    end repeat
end serve

on operate(argv)
    set {appName, fileName, exchangePath} to argv
    if fileName does not start with (exchangePath & "/Reach-") then error "Unexpected test path"
    set leafName to item -1 of (my splitItems(fileName, "/"))
    set stem to item 1 of (my splitItems(leafName, "."))
    set destination to POSIX file fileName
    with timeout of 25 seconds
        if appName = "TextEdit" then
            tell application id "com.apple.TextEdit"
                set doc to my findTextEdit(fileName, leafName, stem)
                try
                    set originalState to my textState(doc)
                    set {changes, predicted} to my decide(exchangePath, originalState)
                    my checkState(originalState, my textState(doc))
                    repeat with changeItem in changes
                        set {loc, newValue, fontName} to contents of changeItem
                        if fontName = "" then
                            set word loc of text of doc to newValue
                        else
                            set font of word loc of text of doc to fontName
                        end if
                    end repeat
                    my checkState(predicted, my textState(doc))
                    if changes is not {} then save doc
                    close doc saving no
                    if exists (first document whose name is leafName or name is stem) then error "Document still open"
                    set reopened to open destination
                    my checkState(fileName, path of reopened)
                    set doc to reopened
                    set finalState to my textState(doc)
                on error why number codeNumber
                    try
                        close doc saving no
                    end try
                    error why number codeNumber
                end try
                close doc saving no
                return finalState
            end tell
        else if appName = "Pages" then
            tell application id "com.apple.Pages"
                set doc to my findPages(fileName, leafName, stem)
                try
                    set originalState to my pageState(doc)
                    set {changes, predicted} to my decide(exchangePath, originalState)
                    my checkState(originalState, my pageState(doc))
                    repeat with changeItem in changes
                        set {loc, newValue, fontName} to contents of changeItem
                        if fontName = "" then
                            set word loc of body text of doc to newValue
                        else
                            set font of word loc of body text of doc to fontName
                        end if
                    end repeat
                    my checkState(predicted, my pageState(doc))
                    if changes is not {} then save doc
                    close doc saving no
                    if exists (first document whose name is leafName or name is stem) then error "Document still open"
                    set reopened to open destination
                    my checkState(fileName, POSIX path of (file of reopened as alias))
                    set doc to reopened
                    set finalState to my pageState(doc)
                on error why number codeNumber
                    try
                        close doc saving no
                    end try
                    error why number codeNumber
                end try
                close doc saving no
                return finalState
            end tell
        else if appName = "Numbers" then
            tell application id "com.apple.Numbers"
                set doc to my findNumbers(fileName, leafName, stem)
                try
                    set grid to table 1 of sheet 1 of doc
                    set originalState to my rangeState(grid)
                    set {changes, predicted} to my decide(exchangePath, originalState)
                    my checkState(originalState, my rangeState(grid))
                    repeat with changeItem in changes
                        set {loc, newValue, fontName} to contents of changeItem
                        if loc < 5 or loc > 9 or loc mod 3 = 1 or fontName is not "" then error "Protected cell"
                        set value of cell (my cellLabelForIndex(loc)) of grid to newValue
                    end repeat
                    my checkState(predicted, my rangeState(grid))
                    if changes is not {} then save doc
                    close doc saving no
                    if exists (first document whose name is leafName or name is stem) then error "Document still open"
                    set reopened to open destination
                    my checkState(fileName, POSIX path of (file of reopened as alias))
                    set doc to reopened
                    set finalState to my rangeState(table 1 of sheet 1 of doc)
                on error why number codeNumber
                    try
                        close doc saving no
                    end try
                    error why number codeNumber
                end try
                close doc saving no
                return finalState
            end tell
        end if
    end timeout
    error "Unexpected app"
end operate

on checkState(leftState, rightState)
    considering case, white space, punctuation and diacriticals
        if leftState is not rightState then error "Unexpected document state"
    end considering
end checkState

on splitItems(s, delimiter)
    set previous to AppleScript's text item delimiters
    set AppleScript's text item delimiters to delimiter
    set pieces to text items of s
    set AppleScript's text item delimiters to previous
    return pieces
end splitItems

on persist(payload, fileName)
    set stateText to current application's NSString's stringWithString:payload
    set stateData to stateText's dataUsingEncoding:4
    set wrote to stateData's writeToFile:fileName atomically:true
    if not wrote then error "Could not persist the app observation"
end persist

on decide(exchangePath, originalState)
    my persist(originalState & linefeed & "READY", exchangePath & "/observed.txt")
    set commandsFile to exchangePath & "/commands.txt"
    repeat 500 times
        set commandText to current application's NSString's stringWithContentsOfFile:commandsFile encoding:4 |error|:(missing value)
        if commandText is missing value then error "Action unavailable"
        set payload to commandText as text
        if payload is not "waiting" then exit repeat
        delay 0.01
    end repeat
    if payload is "waiting" then error "No decision received"
    if payload is "stop" then return {{}, originalState}
    set parts to my splitItems(payload, "##PLAN##")
    if (count parts) is not 2 then error "Invalid edit"
    set changes to {}
    repeat with stepText in my splitItems(item 1 of parts, ";")
        set {positionText, newValue, fontName} to my splitItems(contents of stepText, "|")
        set end of changes to {positionText as integer, newValue, fontName}
    end repeat
    return {changes, item 2 of parts}
end decide

on findTextEdit(fileName, leafName, stem)
    my openDocument(fileName, "com.apple.TextEdit")
    tell application id "com.apple.TextEdit"
        repeat 150 times
            set matches to (get documents whose name is leafName or name is stem)
            if (count matches) > 1 then error "Ambiguous document"
            if (count matches) = 1 then
                set candidate to item 1 of matches
                my checkState(fileName, path of candidate)
                return candidate
            end if
            delay 0.01
        end repeat
    end tell
    error "No matching document"
end findTextEdit

on findPages(fileName, leafName, stem)
    my openDocument(fileName, "com.apple.Pages")
    tell application id "com.apple.Pages"
        repeat 150 times
            set matches to (get documents whose name is leafName or name is stem)
            if (count matches) > 1 then error "Ambiguous document"
            if (count matches) = 1 then
                set candidate to item 1 of matches
                my checkState(fileName, POSIX path of (file of candidate as alias))
                return candidate
            end if
            delay 0.01
        end repeat
    end tell
    error "No matching document"
end findPages

on findNumbers(fileName, leafName, stem)
    my openDocument(fileName, "com.apple.Numbers")
    tell application id "com.apple.Numbers"
        repeat 150 times
            set matches to (get documents whose name is leafName or name is stem)
            if (count matches) > 1 then error "Ambiguous document"
            if (count matches) = 1 then
                set candidate to item 1 of matches
                my checkState(fileName, POSIX path of (file of candidate as alias))
                return candidate
            end if
            delay 0.01
        end repeat
    end tell
    error "No matching document"
end findNumbers

on rangeState(grid)
    tell application id "com.apple.Numbers" to set allValues to value of cells of range "A1:C3" of grid
    if (count allValues) is not 9 then error "Unexpected table range"
    set linesList to {}
    repeat with n from 1 to 9 by 3
        set end of linesList to my joinItems(items n thru (n + 2) of allValues, tab)
    end repeat
    return (my joinItems(linesList, linefeed)) & linefeed & "##"
end rangeState
