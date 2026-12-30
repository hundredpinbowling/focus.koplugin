return {
    { "typing the exit phrase ends the session", function(t)
        t.goTo(10)
        t.startSession()
        local phrase = t.openExit()
        local words = 0
        for _ in phrase:gmatch("%l+") do words = words + 1 end
        t.equal(words, 4, "words in the phrase")
        t.typeText(phrase)
        t.equal(t.phrase(), phrase, "phrase while typing")
        t.tapText("End session")
        t.equal(#t.windows(), 0, "windows")
        t.check(not t.sessionIsActive(), "still active")
        t.equal(t.page(), 10, "page")
    end },
    { "a typo can be corrected without starting again", function(t)
        t.startSession()
        local phrase = t.openExit()
        t.typeText(phrase .. "x")
        t.tapText("End session")
        t.equal(t.phrase(), phrase, "phrase")
        t.check(t.see("^" .. phrase .. "x$"), "the typed text is gone")
        t.tapText("\u{E76D}") -- backspace
        t.tapText("End session")
        t.check(not t.sessionIsActive(), "still active")
    end },
    { "capitals and extra spaces are ignored", function(t)
        t.startSession()
        local phrase = t.openExit()
        t.setInput("  " .. phrase:upper():gsub(" ", "   ") .. " ")
        t.tapText("End session")
        t.check(not t.sessionIsActive(), "still active")
    end },
    { "an empty, partial or joined-up phrase does not end the session", function(t)
        t.startSession()
        local phrase = t.openExit()
        for _, text in ipairs({ "", (phrase:gsub(" %l+$", "")), (phrase:gsub(" ", "")) }) do
            t.setInput(text)
            t.tapText("End session")
            t.equal(t.phrase(), phrase, "phrase")
        end
        t.tapText("Cancel")
        t.check(t.sessionIsActive())
    end },
    { "cancelling returns to the session", function(t)
        t.goTo(10)
        t.startSession()
        t.openExit()
        t.tapText("Cancel")
        t.equal(#t.windows(), 0, "windows")
        t.equal(t.page(), 10, "page")
        t.check(t.sessionIsActive())
    end },
    { "the phrase is new each time", function(t)
        t.startSession()
        local first = t.openExit()
        t.tapText("Cancel")
        t.check(t.openExit() ~= first, "same phrase")
    end },
}
