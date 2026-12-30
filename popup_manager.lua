local PopupManager = {}

PopupManager.activePopup = {}

local popup = require("popup")
local Cell = require("cell")
local Button = require("button")
local TextInput = require("text_input")
local GraphicsButton = require("graphics_button")
local ERROR_CHECK = require("constants").ERROR_CHECK

local CELL_TYPE = require("constants").CELL_TYPE
local Fonts = require("constants").FONTS
local FONT_SIZE = require("constants").FONT_SIZE

local LEAVE_NAME = require("constants").LEAVE_NAME
local LEAVE_ORDER = require("constants").LEAVE_ORDER
local LEAVE_AMOUNT = require("constants").LEAVE_AMOUNT

local POSITION = require("constants").POSITION

local EmployeeLeaveDataPopup = require("employee_leave_data_popup")

function PopupManager.registerPopup(popup)
    table.insert(PopupManager.activePopup, popup)
end

local function closePopup(value)
    if #PopupManager.activePopup > 0 then
        table.remove(PopupManager.activePopup)
        if value then
            for i = 1, value, 1 do
                table.remove(PopupManager.activePopup, #PopupManager.activePopup)
            end
        end
    end
end

local function setInputTitles(popup, x, y, text)
    local width = 300
    local height = 70
    local inputTitle = Button:new(x, y, width, height, text)
    inputTitle:setTextToLeft()
    popup:addChild(inputTitle)
end

local function editEmployeePopup(name, EmployeeManager, func)
    local newPopup = popup:new(800, 600, closePopup)
    local x = 50
    local y = 70
    setInputTitles(newPopup, x, y,     "총 연차 횟수")
    setInputTitles(newPopup, x, y * 2, "연차 시작 월")
    setInputTitles(newPopup, x, y * 3, "직책")
    local maxLeaveInput = TextInput:new(x + 300, y, 300, y)
    newPopup:addChild(maxLeaveInput)
    local startMonthInput = TextInput:new(x + 300, y * 2, 300, y)
    newPopup:addChild(startMonthInput)
    local positionInput = TextInput:new(x + 300, y * 3, 300, y)
    newPopup:addChild(positionInput)

    local confirm = GraphicsButton.createButton(x + 100, y * 6 + 40, "확인")
    newPopup:addChild(confirm)
    confirm:setOnClick(
        function()
            local data = EmployeeManager.database[name]
            local employmentYear = data.employmentYear
            local startYear = data.leaveStartYear
            local maxLeave_text = maxLeaveInput:returnText()
            local startMonth_text = startMonthInput:returnText()
            local position_text = positionInput:returnText()
            
            local maxLeave = data.maxLeave
            if maxLeave_text and maxLeave_text:match("%S") then maxLeave = tonumber(maxLeave_text) end

            local startMonth = data.leaveStartMonth
            if startMonth_text and startMonth_text:match("%S") then startMonth = tonumber(startMonth_text) end

            local position = data.position
            if position_text and position_text:match("%S") then position = position_text end

            local error_check, validity = 
                EmployeeManager.editEmployee(name, employmentYear, maxLeave, startYear, startMonth, position)

            if error_check == ERROR_CHECK.SUCCESS then closePopup() func() end

            PopupManager.message_popup(validity)

        end
    )

    table.insert(PopupManager.activePopup, newPopup)
end

local function rightClickPopup(edit_func, delete_func)
    local newPopup = popup:new(100, 100)
    local x, y = love.mouse.getPosition()
    newPopup:setPositionToClick(x, y)

    x = 0
    y = 10
    local width = 100
    local height = 40

    local editButton = Button:new(x, y, width, height, "수정")
    editButton:setOnClick(function () edit_func() end)
    local deleteButton = Button:new(x, y + height, width, height, "삭제")
    deleteButton:setOnClick(function () delete_func() end)
    newPopup:addChild(editButton)
    newPopup:addChild(deleteButton)

    table.insert(PopupManager.activePopup, newPopup)
end

local function smallSelectionPopup(start, selections, type, onSelect)
    local newPopup = popup:new(200, 300)
    local x, y = love.mouse.getPosition()
    newPopup:setPositionToClick(x, y)
    newPopup.is_scrollable = true
    newPopup:setScrollWindow(200, 250)

    x = 30
    y = 25
    local width = 140
    local height = 40

    newPopup.itemStride = height

    local concat = ""
    if type == CELL_TYPE.MONTH then
        concat = "월"
    end

    if type == CELL_TYPE.YEAR or type == CELL_TYPE.MONTH then
        for i = 1, selections do
            local number = start + i - 1
            local button = Button:new(x, y + (height * (i - 1)), width, height, tostring(number) .. concat)
            button.isStatic = false
            button.textToLeft = true

            button:setOnClick(
                function ()
                    if onSelect then
                        onSelect(number)
                    end
                    closePopup()
                end
            )

            newPopup:addChild(button)
        end
    end

    if type == CELL_TYPE.LEAVE_SELECTION then
        for i = 1, #LEAVE_ORDER, 1 do
            local leaveName = LEAVE_NAME[LEAVE_ORDER[i]]
            local button = Button:new(x, y + (height * (i - 1)), width, height, leaveName)
            button.isStatic = false
            button.textToLeft = true

            button:setOnClick(
                function ()
                    if onSelect then
                        onSelect(LEAVE_ORDER[i])
                    end
                end
            )

            newPopup:addChild(button)
        end
    end

    table.insert(PopupManager.activePopup, newPopup)
end

local function loopThroughPosition(EmployeeManager, value)
    local arr = {}
    for k, v in pairs(EmployeeManager.database) do
        if v.position == value then
            table.insert(arr, k)
        end
    end
    return arr
end

local function orderEmployeeByPosition(EmployeeManager)
    local arr = {}

    for i = 1, #POSITION, 1 do
        local key = loopThroughPosition(EmployeeManager, POSITION[i])
        if #key > 0 then
            table.sort(key, function (a, b)
                local dataA = EmployeeManager.database[a]
                local dataB = EmployeeManager.database[b]

                if dataA.employmentYear ~= dataB.employmentYear then
                    return dataA.employmentYear < dataB.employmentYear
                end
                
                return a < b
            end)
            table.insert(arr, key) 
        end
    end

    local function flattenArray(arr)
        local flat = {}
        for _, list in ipairs(arr) do
            for _, value in ipairs(list) do
                flat[#flat + 1] = value
            end
        end
        return flat
    end

    return flattenArray(arr)
end

local function openApplyLeavePopup(year, month, day, EmployeeManager, func, checkAdmin)
    local applyLeavePopup = popup:new(600, 400)

    -- NEED TO IMPLEMENT POPUP FOR EMPLOYEE'S APPLYING LEAVE
    applyLeavePopup.is_scrollable = true
    applyLeavePopup:setScrollWindow(600, 400)

    local x = 50
    local y = 0
    local width = 300
    local height = 50

    applyLeavePopup.itemStride = height

    local sortedNames = orderEmployeeByPosition(EmployeeManager)

    for i, name in ipairs(sortedNames) do
        local employee = Button:new(x, y + (height * (i - 1)), width, height, name)
        employee.isStatic = false
        employee:setOnClick(
            function ()
                smallSelectionPopup(1, 1, CELL_TYPE.LEAVE_SELECTION, function (amount)
                    local error, message = EmployeeManager.useLeave(name, year, month, day, amount, checkAdmin)
                    if error == ERROR_CHECK.SUCCESS then 
                        closePopup(2) 
                        func() 
                        PopupManager.message_popup(message)
                    elseif error == ERROR_CHECK.CARRY_CONFIRM then
                        PopupManager.message_popup(message, function ()
                            local confirmError, confirmMessage = 
                                EmployeeManager.useLeave(name, year, month, day, amount, checkAdmin, true)
                            if confirmError == ERROR_CHECK.SUCCESS then
                                closePopup(2)
                                func()
                            end
                            PopupManager.message_popup(confirmMessage)
                        end)
                    else
                        PopupManager.message_popup(message)
                    end
                end)
            end
        )
        applyLeavePopup:addChild(employee)
    end

    table.insert(PopupManager.activePopup, applyLeavePopup)
end

local function editCancelLeave(name, year, month, day, amount_key, EmployeeManager, func, checkAdmin)
    rightClickPopup(
        function ()
            -- edit leave function
            smallSelectionPopup(1, 1, CELL_TYPE.LEAVE_SELECTION,
                function (amountEdit)
                    local error, message = 
                        EmployeeManager.editLeave(name, year, month, day, amount_key, amountEdit, checkAdmin)
                    if error == ERROR_CHECK.SUCCESS then
                        closePopup(2)
                        func()
                        PopupManager.message_popup(message)
                    elseif error == ERROR_CHECK.CARRY_CONFIRM then
                        PopupManager.message_popup(message, function ()
                            local confirmError, confirmMessage = 
                                EmployeeManager.editLeave(name, year, month, day, amount_key, amountEdit, checkAdmin, true)
                            if confirmError == ERROR_CHECK.SUCCESS then
                                closePopup(2)
                                func()
                            end
                            PopupManager.message_popup(confirmMessage)
                        end)
                    else
                        PopupManager.message_popup(message)
                    end
                end
            )
        end,
        function ()
            -- delete leave function
            local error, message = 
                EmployeeManager.cancelLeave(name, year, month, day, amount_key, checkAdmin)
            if error == ERROR_CHECK.SUCCESS then closePopup(1) func() end
            PopupManager.message_popup(message)
        end
    )
end

function PopupManager.setCellPopup(cell, width, height, year, month, day, isHoliday, employeeList, 
    EmployeeManager, func, checkAdmin, calculateUpToDateLeaves)
    cell:setOnClick(
        function()
            if cell.type == CELL_TYPE.YEAR or cell.type == CELL_TYPE.MONTH then return end
            if isHoliday then return end

            local popupCell = popup:new(width, height, closePopup)
            
            local date = string.format("%02d/%02d/%02d", year, month, day)
            local setDate = Button:new(0, 0, 200, 50, date)

            popupCell:addChild(setDate)

            if employeeList then
                local x = 20
                local y = 50
                local height = 30

                for i = #employeeList, 1, -1 do
                    local listItem = employeeList[i]
                    local employeeName = listItem.name
                    local leaveType = listItem.key

                    local index = 1
                    local empData = EmployeeManager.database[employeeName]
                    local leaveLimit = empData
                        and empData.leaveDates
                        and empData.leaveDates[year]
                        and empData.leaveDates[year][month]
                        and empData.leaveDates[year][month][day]
                    if leaveLimit then
                        for j, key in ipairs(leaveLimit) do
                            if key == leaveType then
                                index = j
                                break
                            end
                        end
                    end

                    local leaveName = LEAVE_NAME[leaveType]
                    local usedLeave, isCarried = calculateUpToDateLeaves(employeeName, year, month, day, index)
                    local concat = employeeName .. " (" .. leaveName .. ") " .. usedLeave
                    local employee = Button:new(x, y + ((i - 1) * height), width - 40, height, concat)
                    employee:setTextToLeft()
                    employee.font_size = FONT_SIZE.small_medium
                    employee.isStatic = false
                    if isCarried then
                        employee:setFontColor("RED")
                    end
                    employee:setOnRightClick(
                        function ()
                            editCancelLeave(employeeName, year, month, day, leaveType, EmployeeManager, func, checkAdmin)
                        end
                    )
                    popupCell:addChild(employee)
                end
            end
            
            local applyLeaveButton = Button:new(20, height - 50, 120, 40, "연차신청")
            applyLeaveButton:setOnClick(
                function()
                    openApplyLeavePopup(year, month, day, EmployeeManager, func, checkAdmin)
                end
            )
            applyLeaveButton:setDrawLine()
            popupCell:addChild(applyLeaveButton)

            popupCell:setScrollWindow(width - 20, height - 100)
            popupCell.itemStride = 30
            popupCell.is_scrollable = true

            PopupManager.registerPopup(popupCell)
        end
    )
end

function PopupManager.setYearPopup(cell, year, onSelect)
    cell:setOnClick(
        function ()
            smallSelectionPopup(2018, year - 2018 + 1, cell.type, onSelect)
        end
    )
end

function PopupManager.setMonthPopup(cell, onSelect)
    cell:setOnClick(
        function ()
            smallSelectionPopup(1, 12, cell.type, onSelect)
        end
    )
end

function PopupManager.addEmployee(EmployeeManager, func)
    local newPopup = popup:new(800, 600, closePopup)
    local x = 50
    local y = 70
    setInputTitles(newPopup, x, y,     "이름")
    setInputTitles(newPopup, x, y * 2, "입사 연도")
    setInputTitles(newPopup, x, y * 3, "총 연차 횟수")
    setInputTitles(newPopup, x, y * 4, "연차 시작 연도")
    setInputTitles(newPopup, x, y * 5, "연차 시작 월")
    setInputTitles(newPopup, x, y * 6, "직책")
    local nameInput = TextInput:new(x + 300, y, 300, y)
    newPopup:addChild(nameInput)
    local employmentYearInput = TextInput:new(x + 300, y * 2, 300, y)
    newPopup:addChild(employmentYearInput)
    local maxLeaveInput = TextInput:new(x + 300, y * 3, 300, y)
    newPopup:addChild(maxLeaveInput)
    local startYearInput = TextInput:new(x + 300, y * 4, 300, y)
    newPopup:addChild(startYearInput)
    local startMonthInput = TextInput:new(x + 300, y * 5, 300, y)
    newPopup:addChild(startMonthInput)
    local positionInput = TextInput:new(x + 300, y *6, 300, y)
    newPopup:addChild(positionInput)

    local confirm = GraphicsButton.createButton(x + 100, y * 7 + 30, "확인")
    newPopup:addChild(confirm)
    confirm:setOnClick(
        function()
            local name = nameInput:returnText()
            local employmentYear = tonumber(employmentYearInput:returnText())
            local maxLeave = tonumber(maxLeaveInput:returnText())
            local startYear = tonumber(startYearInput:returnText())
            local startMonth = tonumber(startMonthInput:returnText())

            local position = "사원"

            local position_text = positionInput:returnText()
            if position_text and position_text:match("%S") then
                position = position_text
            end

            local error_check, validity = 
                EmployeeManager.addEmployee(name, employmentYear, maxLeave, startYear, startMonth, position)

            if error_check == ERROR_CHECK.SUCCESS then closePopup() func() end
            PopupManager.message_popup(validity)
        end
    )

    table.insert(PopupManager.activePopup, newPopup)
end

function PopupManager.showEmployee(EmployeeManager, calendarChanged, setYearMonth)
    local newPopup = popup:new(230, 500)
    newPopup.is_scrollable = true
    local x, y = love.mouse.getPosition()
    local reverse = true
    newPopup:setPositionToClick(x, y, reverse)
    newPopup:setScrollWindow(220, 450)

    x = 15
    y = 25
    local width = 200
    local height = 50

    newPopup.itemStride = height

    local sortedNames = orderEmployeeByPosition(EmployeeManager)

    for i, name in ipairs(sortedNames) do
        local employee = Button:new(x, y + (height * (i - 1)), width, height, name)
        employee:setTextToLeft()
        employee.isStatic = false
        employee:setOnRightClick(
            function ()
                rightClickPopup( 
                    function ()
                        closePopup(1)
                        editEmployeePopup(name, EmployeeManager, calendarChanged)
                    end,
                    function ()
                        PopupManager.message_popup("삭제하시겠습니까?",
                            function ()
                                closePopup(1)
                                local error, message = EmployeeManager.deleteEmployee(name)
                                PopupManager.message_popup(message)
                                calendarChanged()
                            end
                        )
                    end
                )
            end
        )
        employee:setOnDoubleClick(
            function ()
                closePopup()
                EmployeeLeaveDataPopup.employee(EmployeeManager, PopupManager, name, setYearMonth, closePopup)
            end
        )
        newPopup:addChild(employee)
    end

    table.insert(PopupManager.activePopup, newPopup)
end

function PopupManager.showAllEmployee(EmployeeManager, setYearMonth)
    EmployeeLeaveDataPopup.allEmployees(EmployeeManager, PopupManager, setYearMonth, closePopup, orderEmployeeByPosition)
end

function PopupManager.message_popup(text, func)
    local width = Fonts.medium:getWidth(text)
    local height = Fonts.medium:getHeight()
    local popupWidth = width < 400 and 500 or width * 1.25
    local newPopup = popup:new(popupWidth, 200, closePopup)
    local x = (popupWidth - width) / 2
    local y = (200 - height) / 2

    if func then
        y = y - 20
    end

    local textMessage = Button:new(x, y, width, height, text)
    newPopup:addChild(textMessage)

    if func then
        local buttonWidth = 100
        local buttonHeight = 40
        local y = newPopup.height - buttonHeight - 10
        
        local confirm = Button:new(10, y, buttonWidth, buttonHeight, "예")
        confirm:setOnClick(
            function ()
                closePopup()
                if func then func() end
            end
        )
        local cancel = Button:new(newPopup.width - buttonWidth - 10, y, buttonWidth, buttonHeight, "아니요")
        cancel:setOnClick(
            function ()
                closePopup()
            end
        )
        newPopup:addChild(confirm)
        newPopup:addChild(cancel)
    end

    PopupManager.registerPopup(newPopup)
    return newPopup
end

return PopupManager