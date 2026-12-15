-- Local study only. The Python runner allocates a new private folder for each case.
-- No model text is evaluated. The driver edits only the document it opened.
on run argv
    set {appName, operation, fileName, initialText, verifyState, locationNumber, newValue, fontName} to argv
    if fileName does not contain "/Reach-" then error "Unexpected test path"
    set loc to locationNumber as integer
    set destination to POSIX file fileName
    with timeout of 25 seconds
        if appName = "TextEdit" then
            tell application id "com.apple.TextEdit"
                set doc to open destination
                try
                    set docSnapshot to my textState(doc)
                    if operation is "apply" then
                        if docSnapshot is not verifyState then error "Document changed"
                        if fontName = "" then
                            set word loc of text of doc to newValue
                        else
                            set font of word loc of text of doc to fontName
                        end if
                        save doc
                    end if
                on error why number codeNumber
                    close doc saving no
                    error why number codeNumber
                end try
                close doc saving no
                return docSnapshot
            end tell
        else if appName = "Pages" then
            tell application id "com.apple.Pages"
                if operation is "create" then
                    set doc to make new document
                else
                    set doc to open destination
                end if
                try
                    if operation is "create" then
                        set body text of doc to initialText
                        save doc in destination
                    end if
                    set docSnapshot to my pageState(doc)
                    if operation is "apply" then
                        if docSnapshot is not verifyState then error "Document changed"
                        if fontName = "" then
                            set word loc of body text of doc to newValue
                        else
                            set font of word loc of body text of doc to fontName
                        end if
                        save doc
                    end if
                on error why number codeNumber
                    close doc saving no
                    error why number codeNumber
                end try
                close doc saving no
                return docSnapshot
            end tell
        else if appName = "Numbers" then
            tell application id "com.apple.Numbers"
                if operation is "create" then
                    set doc to make new document
                else
                    set doc to open destination
                end if
                try
                    set grid to table 1 of sheet 1 of doc
                    if operation is "create" then
                        set format of range "A1:C3" of grid to text
                        set dataValues to words of initialText
                        repeat with n from 1 to 9
                            set value of cell (my cellLabelForIndex(n)) of grid to (item n of dataValues as text)
                        end repeat
                        save doc in destination
                    end if
                    set docSnapshot to my sheetState(grid)
                    if operation is "apply" then
                        if docSnapshot is not verifyState then error "Table changed"
                        if fontName is not "" then error "Only cell values are permitted"
                        set value of cell (my cellLabelForIndex(loc)) of grid to newValue
                        save doc
                    end if
                on error why number codeNumber
                    close doc saving no
                    error why number codeNumber
                end try
                close doc saving no
                return docSnapshot
            end tell
        end if
    end timeout
    error "Unexpected app"
end run

on textState(doc)
    tell application id "com.apple.TextEdit"
        set bodyValue to text of doc as text
        set styles to font of every word of text of doc
    end tell
    return bodyValue & linefeed & "##" & (my joinItems(styles, "|"))
end textState

on pageState(doc)
    tell application id "com.apple.Pages"
        set bodyValue to body text of doc as text
        set styles to font of every word of body text of doc
    end tell
    return bodyValue & linefeed & "##" & (my joinItems(styles, "|"))
end pageState

on cellLabelForIndex(n)
    return item n of {"A1", "B1", "C1", "A2", "B2", "C2", "A3", "B3", "C3"}
end address

on sheetState(grid)
    set theRows to {}
    repeat with r from 0 to 2
        set oneRow to {}
        repeat with c from 1 to 3
            tell application id "com.apple.Numbers" to set end of oneRow to (value of cell (my cellLabelForIndex(3 * r + c)) of grid as text)
        end repeat
        set end of theRows to my joinItems(oneRow, tab)
    end repeat
    return (my joinItems(theRows, linefeed)) & linefeed & "##"
end sheetState

on joinItems(valuesList, separatorText)
    set previous to AppleScript's text item delimiters
    set AppleScript's text item delimiters to separatorText
    set joined to valuesList as text
    set AppleScript's text item delimiters to previous
    return joined
end joinItems
