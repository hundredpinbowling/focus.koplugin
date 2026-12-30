-- Prints "spec<TAB>index<TAB>name" for each test whose name contains the filter.
local dir, filter = arg[1], arg[2]
for i = 3, #arg do
    local spec = arg[i]
    for index, test in ipairs(dofile(dir .. "/specs/" .. spec .. ".lua")) do
        if test[1]:find(filter, 1, true) then
            print(spec .. "\t" .. index .. "\t" .. test[1])
        end
    end
end
