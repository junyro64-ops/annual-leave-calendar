local EmployeeManager = {}
EmployeeManager.database = {}
EmployeeManager.leaveDateList = {}

local deletedData = {}

local ERROR_CHECK = require("constants").ERROR_CHECK
local LEAVE_AMOUNT = require("constants").LEAVE_AMOUNT
local POSITION = require("constants").POSITION

local function trim(str)
	if type(str) ~= "string" then return "" end
	return str:match("^%s*(.-)%s*$")
end

local function isValidPosition(pos)
	for _, validPos in ipairs(POSITION) do
		if pos == validPos then
			return true
		end
	end
	return false
end

local function isInteger(v)
	return v ~= nil and math.floor(v) == v	
end

-- Checks if the inputs are valid in addEmployee popup
-- The order of inputs are name, maxLeave, startYear, startMonth
local validationRules = {
	function(value) return value ~= nil and string.len(value) > 0 end;
	function(value) return isInteger(value) and (value > 1999) and (value <= os.date("*t").year) end;
	function(value) return value ~= nil and (value > 0) and (value < 50) end;
	function(value) 
		local year = os.date("*t").year
		return isInteger(value) and ((value >= year - 1) and (value <= year))
	end;
	function(value) return isInteger(value) and (0 < value) and (value < 13) end;
	function(value) return value ~= nil and isValidPosition(value) end
}

local validationCheck = {
	"이름이 입력되지 않았습니다.",
	"유효하지 않은 입사 연도입니다.",
	"유효하지 않은 연차 횟수입니다.",
	"시작연도는 작년부터 가능합니다.",
	"유요하지 않은 월입니다.",
	"유효하지 않은 직책입니다."
}

local function validate(name, employmentYear, maxLeave, year, month, position)
	local inputData = {name, employmentYear, maxLeave, year, month, position}

	for i, validation in ipairs(validationRules)do
		local value = inputData[i]
		if validation and not validation(value) then 
			return false, validationCheck[i]
		end
	end

	return true, 0
end

function EmployeeManager.addEmployee(name, employmentYear, maxLeave, year, month, position)
	name = trim(name)
	position = trim(position)

	local validation, check = validate(name, employmentYear, maxLeave, year, month, position)
	if not validation then
		return ERROR_CHECK.INVALID_DATA, check
	end

	local now = os.date("*t")
	local monthsPassed = ((now.year - year) * 12) + (now.month - month)
	if monthsPassed < 0 then
		return ERROR_CHECK.INVALID_DATA, "연차 시작 월은 현재 월 이후일 수 없습니다."
	elseif monthsPassed >= 12 then
		return ERROR_CHECK.INVALID_DATA, "이미 지난 연차 주기입니다. 현재 주기의 시작 연도와 월을 입력해주세요."
	end
	
	if EmployeeManager.database[name .. " " .. position] then return ERROR_CHECK.DATA_EXIST, "등록된 이름입니다" end
	
	EmployeeManager.database[name .. " " .. position] = {
		name = name,
		employmentYear = employmentYear,
		maxLeave = maxLeave,
		leaveStartYear = year,
		leaveStartMonth = month,
		position = position,
		carriedLeave = 0,
		usedLeave = 0,
		leaveDates = {}, -- saves leave names in [year][month][day] table
		pastLeaveData = {}
	}

	local now = os.date("*t")
	EmployeeManager.checkLeaveStart(name .. " " .. position, now.year, now.month)

	return ERROR_CHECK.SUCCESS, "등록됐습니다."
end

local function deleteChangeLeaveData(employee, oldName, newName)
	if employee.leaveDates then
		for year, months in pairs(employee.leaveDates) do
			for month, days in pairs(months) do
				for day, _ in pairs(days) do
					if EmployeeManager.leaveDateList[year] and
						EmployeeManager.leaveDateList[year][month] and
						EmployeeManager.leaveDateList[year][month][day] then
							local list = EmployeeManager.leaveDateList[year][month][day]
							for i = #list, 1, -1 do
								local listItem = list[i]
								if listItem.name == oldName then
									if newName then
										listItem.name = newName
									else
										table.remove(list, i)
									end
								end
							end
					end
				end
			end
		end
	end
end

local function calculateCycleUsedLeave(data, cycleStartyear)
	if not data or not data.leaveDates then return 0 end

	local startMonth = data.leaveStartMonth
	local total = 0

	local function sumMonth (y, m)
		if data.leaveDates[y] and data.leaveDates[y][m] then
			for _, leaveList in pairs(data.leaveDates[y][m]) do
				for _, leaveKey in ipairs(leaveList) do
					total = total + (LEAVE_AMOUNT[leaveKey] or 0)
				end
			end
		end
	end

	for m = startMonth, 12 do
		sumMonth(cycleStartyear, m)
	end

	for m = 1, startMonth - 1 do
		sumMonth(cycleStartyear + 1, m)
	end

	return total

end

-- If this function is called, the popup window that called it must be closed.
function EmployeeManager.editEmployee(_name, employmentYear, maxLeave, year, month, position)
	position = trim(position)
	
	local validation, check = validate(_name, employmentYear, maxLeave, year, month, position)
	if not validation then
		return ERROR_CHECK.INVALID_DATA, check
	end
	
	local data = EmployeeManager.database[_name]
	if not data then
		return ERROR_CHECK.NOT_FOUND, "사원이 없습니다"
	end

	local name = data.name
	local newName = name .. " " .. position
	if data.position ~= position and EmployeeManager.database[newName] then
   		return ERROR_CHECK.DATA_EXIST, "이미 존재하는 이름과 직책입니다."
	end

	data.maxLeave = maxLeave
	data.leaveStartMonth = month

	local now = os.date("*t")
	local monthsPassed = ((now.year - data.leaveStartYear) * 12) + (now.month - data.leaveStartMonth)
	if monthsPassed < 0 then
		data.leaveStartMonth = data.leaveStartMonth - 1
	end

	data.position = position
	data.usedLeave = calculateCycleUsedLeave(data, data.leaveStartYear)
	
	if _name ~= newName then
		EmployeeManager.database[newName] = data
		EmployeeManager.database[_name] = nil
		deleteChangeLeaveData(data, _name, newName)
	end

	local now = os.date("*t")
	EmployeeManager.checkLeaveStart(newName, now.year, now.month)

	return ERROR_CHECK.SUCCESS, "정보를 수정했습니다."
end

function EmployeeManager.deleteEmployee(name)
	if not EmployeeManager.database[name] then 
		return ERROR_CHECK.NOT_FOUND, "사원이 없습니다."
	end

	deleteChangeLeaveData(EmployeeManager.database[name], name)

	deletedData[name] = EmployeeManager.database[name]
	EmployeeManager.database[name] = nil

	return ERROR_CHECK.SUCCESS, "사원 정보를 삭제했습니다."
end

function EmployeeManager.getEmployeeData(name)
	local data = EmployeeManager.database[name]

	if not data then
		return nil
	else
		return data
	end
end

function EmployeeManager.getDeletedData()
	return deletedData
end

local function getCycleStartYear(data, year, month)
	if month < data.leaveStartMonth then
		return year - 1
	end
	return year
end

-- this function should run whenver the application loads
--   so that it can reset the leave record for another year
--   but keep the leave dates data for future checks
function EmployeeManager.checkLeaveStart(name, year, month)
	local data = EmployeeManager.database[name]
	if not data then
		return ERROR_CHECK.FAILED, "데이터가 없습니다."
	end
	local monthsPassed = ((year - data.leaveStartYear) * 12) + (month - data.leaveStartMonth)

	while monthsPassed >= 12 do
		local carry = data.carriedLeave or 0
		local used = data.usedLeave or 0

		data.pastLeaveData = data.pastLeaveData or {}
		data.pastLeaveData[data.leaveStartYear] = {
			maxLeave = data.maxLeave,
			leaveStartMonth = data.leaveStartMonth,
			usedLeave = used,
			carriedLeave = carry
		}

		local remaining = data.maxLeave + carry - used
		data.carriedLeave = (remaining < 0) and remaining or 0
		data.leaveStartYear = data.leaveStartYear + 1
		data.usedLeave = calculateCycleUsedLeave(data, data.leaveStartYear)

		monthsPassed = ((year - data.leaveStartYear) * 12) + (month - data.leaveStartMonth)
	end
end

function EmployeeManager.getPastLeaveData(name, year)
	local data = EmployeeManager.database[name]
	if data and data.pastLeaveData then
		return data.pastLeaveData[year]
	end
	return nil
end

local function checkDate(year, month, checkAdminFunc)
	local checkAdmin = checkAdminFunc()
	if checkAdmin == true then return true end

	local time = os.date("*t")

	if year < time.year then return false end

	if year == time.year and month < time.month then return false end

	return true
end

local function currentCycle(name, year, month)
	local data = EmployeeManager.database[name]

	if year == data.leaveStartYear and month >= data.leaveStartMonth then
		return true
	elseif year == data.leaveStartYear + 1 and month < data.leaveStartMonth then
		return true
	else 
		return false
	end
end

local function lockPastCycleLeave(data, year, month)
	local targetCycleYear = getCycleStartYear(data, year, month)
	if targetCycleYear < data.leaveStartYear then
		return true, "이전 연차 주기는 수정할 수 없습니다."
	end
	return false
end

function EmployeeManager.cancelLeave(name, year, month, day, amount_key, checkAdminFunc)
	local data = EmployeeManager.database[name]

	if not data then
		return ERROR_CHECK.FAILED, "데이터가 없습니다."
	end

	local isPastCycle, message = lockPastCycleLeave(data, year, month)
	if isPastCycle then
		return ERROR_CHECK.FAILED, message
	end

	local check_date = checkDate(year, month, checkAdminFunc)

	if check_date == false then
		return ERROR_CHECK.FAILED, "지난 날짜는 삭제가 불가능합니다. 관리자를 문의해주세요."
	end
	
	local removed = false
	local leaveDates = data.leaveDates
		and data.leaveDates[year]
		and data.leaveDates[year][month]
		and data.leaveDates[year][month][day]

	if leaveDates then
		for i = #leaveDates, 1, -1 do
			if leaveDates[i] == amount_key then
				table.remove(leaveDates, i)
				removed = true
				break
			end
		end
		if #leaveDates == 0 then data.leaveDates[year][month][day] = nil end
	end

	if removed and currentCycle(name, year, month) then
		local amount = LEAVE_AMOUNT[amount_key] or 0
		data.usedLeave = (data.usedLeave or 0) - amount
	end

	local list = EmployeeManager.leaveDateList 
		and EmployeeManager.leaveDateList[year]
		and EmployeeManager.leaveDateList[year][month]
		and EmployeeManager.leaveDateList[year][month][day]

	if list then
		for i = #list, 1, -1 do
			local listItem = list[i]
			if listItem.name == name and listItem.key == amount_key then
				table.remove(list, i)
				break
			end
		end
		if #list == 0 then
			EmployeeManager.leaveDateList[year][month][day] = nil
		end
	end

	return ERROR_CHECK.SUCCESS, "취소했습니다."
end

function EmployeeManager.useLeave(name, year, month, day, amount_key, checkAdminFunc, allowCarry)
	-- amount is LEAVE_NAME constant's key
	-- local data is just a pointer to the employee's database
	-- everything updated on 'data' will actually be set to the employee's database
	local data = EmployeeManager.database[name]

	if not data then
		return ERROR_CHECK.FAILED, "데이터가 없습니다."
	end

	local isPastCycle, message = lockPastCycleLeave(data, year, month)
	if isPastCycle then
		return ERROR_CHECK.FAILED, message
	end

	local check_date = checkDate(year, month, checkAdminFunc)

	if check_date == false then
		return ERROR_CHECK.FAILED, "신청이 불가능합니다. 관리자를 문의해주세요."
	end

	local existingDayLeaves = data.leaveDates
		and data.leaveDates[year]
		and data.leaveDates[year][month]
		and data.leaveDates[year][month][day]

	
	local dayTotal = 0
	if existingDayLeaves then
		for _, key in ipairs(existingDayLeaves) do
			if key == amount_key then
				return ERROR_CHECK.DATA_EXIST, "이미 사용한 연차입니다."
			end
			dayTotal = dayTotal + (LEAVE_AMOUNT[key] or 0)
		end
	end
	if dayTotal + LEAVE_AMOUNT[amount_key] > 1 then
		return ERROR_CHECK.INVALID_DATA, "하루 연차 사용량은 1일을 초과할 수 없습니다."
	end

	local amount = LEAVE_AMOUNT[amount_key] or 0
	local targetCycleYear = getCycleStartYear(data, year, month)
	local isAdmin = checkAdminFunc and checkAdminFunc() or false
	
	if currentCycle(name, year, month) then
		local carry = data.carriedLeave or 0
		data.usedLeave = data.usedLeave or 0
		local effectiveLimit = data.maxLeave + carry
		local newUsed = data.usedLeave + amount

		if newUsed > effectiveLimit then
			if isAdmin then
				if not allowCarry then
					local overage = effectiveLimit - newUsed
					return ERROR_CHECK.CARRY_CONFIRM,
							string.format("연차 한도를 초과합니다 (잔여: %g일). 이월하시겠습니까?", overage)
				end
			else
				return ERROR_CHECK.MAX_REACHED, "연차 횟수를 초과했습니다."
			end
		end

		data.usedLeave = newUsed
	elseif targetCycleYear > data.leaveStartYear then
		local futureCycleUsed = calculateCycleUsedLeave(data, targetCycleYear)
		local pendingCarry = 0
		if targetCycleYear == data.leaveStartYear + 1 then
			local currentRemaining = data.maxLeave + (data.carriedLeave or 0) - (data.usedLeave or 0)
			pendingCarry = (currentRemaining < 0) and currentRemaining or 0
		end
		if (futureCycleUsed + amount) > (data.maxLeave + pendingCarry) then
			return ERROR_CHECK.MAX_REACHED, "연차 횟수를 초과했습니다."
		end
	end

	data.leaveDates = data.leaveDates or {}	
	data.leaveDates[year] = data.leaveDates[year] or {}
	data.leaveDates[year][month] = data.leaveDates[year][month] or {}
	data.leaveDates[year][month][day] = data.leaveDates[year][month][day] or {}
	table.insert(data.leaveDates[year][month][day], amount_key)

	EmployeeManager.leaveDateList = EmployeeManager.leaveDateList or {}
	EmployeeManager.leaveDateList[year] = EmployeeManager.leaveDateList[year] or {}
	EmployeeManager.leaveDateList[year][month] = EmployeeManager.leaveDateList[year][month] or {}
	EmployeeManager.leaveDateList[year][month][day] = EmployeeManager.leaveDateList[year][month][day] or {}
	table.insert(EmployeeManager.leaveDateList[year][month][day], {name = name, key = amount_key})

	return ERROR_CHECK.SUCCESS, "연차 신청이 완료됐습니다."
end

function EmployeeManager.editLeave(name, year, month, day, original_key, edit_key, checkAdminFunc, allowCarry)
	local data = EmployeeManager.database[name]

	if not data then
		return ERROR_CHECK.FAILED, "데이터가 없습니다."
	end

	local isPastCycle, message = lockPastCycleLeave(data, year, month)
	if isPastCycle then
		return ERROR_CHECK.FAILED, message
	end

	local check_date = checkDate(year, month, checkAdminFunc)

	if check_date == false then
		return ERROR_CHECK.FAILED, "지난 날짜는 수정이 불가능합니다. 관리자를 문의해주세요."
	end

	if original_key == edit_key then
		return ERROR_CHECK.INVALID_DATA, "똑같은 연차입니다."
	end

	local leaveDates = data.leaveDates
			and data.leaveDates[year]
			and data.leaveDates[year][month]
			and data.leaveDates[year][month][day]

	local foundOriginal = false
	local dayTotal = 0
	if leaveDates then
		for _, key in ipairs(leaveDates) do
			if key == edit_key then
				return ERROR_CHECK.DATA_EXIST, "해당 날짜에 같은 연차가 존재합니다."
			end
			if key == original_key then
				foundOriginal = true
			end
			dayTotal = dayTotal + (LEAVE_AMOUNT[key] or 0)
		end
	end
	if not foundOriginal then
		return ERROR_CHECK.NOT_FOUND, "수정할 연차 데이터가 없습니다."
	end
	if (dayTotal - LEAVE_AMOUNT[original_key] + LEAVE_AMOUNT[edit_key]) > 1 then
		return ERROR_CHECK.INVALID_DATA, "하루 연차 사용량은 1일을 초과할 수 없습니다."
	end

	local amountOriginal = LEAVE_AMOUNT[original_key]
	local amountEdit = LEAVE_AMOUNT[edit_key]
	local targetCycleYear = getCycleStartYear(data, year, month)
	local isAdmin = checkAdminFunc and checkAdminFunc() or false

	if currentCycle(name, year, month) then
		local carry = data.carriedLeave or 0
		data.usedLeave = data.usedLeave or 0
		local effectiveLimit = data.maxLeave + carry
		local newUsed = data.usedLeave - amountOriginal + amountEdit

		if newUsed > effectiveLimit and amountEdit > amountOriginal then
			if isAdmin then
				if not allowCarry then
					local overage = effectiveLimit - newUsed
					return ERROR_CHECK.CARRY_CONFIRM, string.format("연차 한도를 초과합니다 (잔여: %g일). 이월하시겠습니까?", overage)
				end
			else
				return ERROR_CHECK.MAX_REACHED, "연차 횟수를 초과했습니다."
			end
		end
		data.usedLeave = newUsed
	elseif targetCycleYear > data.leaveStartYear then
		local futureCycleUsed = calculateCycleUsedLeave(data, targetCycleYear)
		local pendingCarry = 0
		if targetCycleYear == data.leaveStartYear + 1 then
			local currentRemaining = data.maxLeave + (data.carriedLeave or 0) - (data.usedLeave or 0)
			pendingCarry = (currentRemaining < 0) and currentRemaining or 0
		end
		if (futureCycleUsed - amountOriginal + amountEdit) > (data.maxLeave + pendingCarry) and amountEdit > amountOriginal then
			return ERROR_CHECK.MAX_REACHED, "연차 횟수를 초과했습니다."
		end
	end

	if leaveDates then
		for i, key in ipairs(leaveDates) do
			if key == original_key then
				leaveDates[i] = edit_key
				break
			end
		end
	end

	local list = EmployeeManager.leaveDateList
			and EmployeeManager.leaveDateList[year]
			and EmployeeManager.leaveDateList[year][month]
			and EmployeeManager.leaveDateList[year][month][day]
	if list then
		for _, v in ipairs(list) do
			if v.name == name and v.key == original_key then
				v.key = edit_key
				break
			end
		end
	end

	return ERROR_CHECK.SUCCESS, "연차 수정이 완료됐습니다."
end

return EmployeeManager