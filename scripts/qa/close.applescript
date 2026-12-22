on ours(u)
    return (u starts with "file:///private/tmp/dcqa.REPLACE/") or (u starts with "file:///tmp/dcqa.REPLACE/") or (u starts with "/private/tmp/dcqa.REPLACE/") or (u starts with "/tmp/dcqa.REPLACE/")
end ours
tell application "TextEdit"
    repeat with d in (get documents)
        try
            if my ours(path of d) then close d saving no
        end try
    end repeat
end tell
tell application "Finder"
    repeat with w in (get Finder windows)
        try
            if my ours(POSIX path of (target of w as alias)) then close w
        end try
    end repeat
end tell
tell application "Safari"
    repeat with w in (get windows)
        repeat with j from (count tabs of w) to 1 by -1
            try
                if my ours(URL of tab j of w) then close tab j of w
            end try
        end repeat
    end repeat
end tell
tell application "Xcode"
    repeat with d in (get documents)
        try
            if my ours(path of d) then close d saving no
        end try
    end repeat
end tell
