return {
    { "long-pressing the menu item shows the version and where to report problems", function(t)
        t.openToolsMenu()
        t.holdText("Focus session")
        t.check(t.see("Focus %d+%.%d+%.%d+.*KOReader 2026.*/issues"), "no version")
    end },
}
