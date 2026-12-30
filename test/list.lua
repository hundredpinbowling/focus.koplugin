-- Prints "spec<TAB>index<TAB>name" for each test that matches.
local dir, only_spec, filter = arg[1], arg[2], arg[3]
for _, spec in ipairs({ "starting", "blocking", "allowed", "panel", "early_exit", "endings", "popups" }) do
    local file = io.open(dir .. "/specs/" .. spec .. ".lua")
    if file and (only_spec == "" or only_spec == spec) then
        file:close()
        for index, test in ipairs(dofile(dir .. "/specs/" .. spec .. ".lua")) do
            if test[1]:find(filter, 1, true) then
                print(spec .. "\t" .. index .. "\t" .. test[1])
            end
        end
    end
end
