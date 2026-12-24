extends RefCounted

const PREVIEW_RECORDS := &"_bobux_preview_game_data"


static func preview_request(service: Node, operation: String, payload: Dictionary) -> Dictionary:
	if not is_instance_valid(service):
		return {"error": "DATASTORE_PREVIEW_CLOSED"}
	var id := JSON.stringify([payload.store, payload.scope, payload.key])
	var records: Dictionary = service.get_meta(PREVIEW_RECORDS, {})
	var previous: Dictionary = records.get(id, {"revision": 0, "exists": false, "value": null})
	if operation == "read":
		return {"result": previous.duplicate(true)}
	if int(payload.expectedRevision) != int(previous.revision):
		return {"error": "REVISION_CONFLICT"}
	if payload.has("metadata") and JSON.stringify(payload.metadata).to_utf8_buffer().size() > 300:
		return {"error": "INVALID_ARGUMENT: data store metadata exceeds its size limit"}
	var removed := bool(payload.get("remove", false))
	var current := {"revision": int(previous.revision) + 1, "exists": not removed, "value": payload.get("value")}
	if not removed:
		var time := int(Time.get_unix_time_from_system() * 1000.0)
		var old_info: Dictionary = previous.get("keyInfo", {})
		current["keyInfo"] = {
			"createdTime": old_info.get("createdTime", time), "updatedTime": time,
			"metadata": payload.get("metadata", old_info.get("metadata", {})),
			"userIds": payload.get("userIds", old_info.get("userIds", [])),
		}
	records[id] = current.duplicate(true)
	service.set_meta(PREVIEW_RECORDS, records)
	return {"result": current}


const SOURCE := """
do
    local begin, poll, new_id = __bobux_data_begin, __bobux_data_poll, __bobux_data_id
    local preview = __bobux_data_preview
    local is_server, enabled = __bobux_data_server, __bobux_data_enabled
    __bobux_data_begin, __bobux_data_poll, __bobux_data_id = nil, nil, nil
    __bobux_data_server, __bobux_data_enabled, __bobux_data_preview = nil, nil, nil
    if begin then
        local original_get, original_find = game.GetService, game.FindService
        local raw = original_get(game, 'DataStoreService')
        local service, stores = {}, {}
        function service:IsA(class) return raw:IsA(class) end
        function service:GetFullName() return raw:GetFullName() end
        setmetatable(service, {__index = function(_, key)
            local member = raw[key]
            if type(member) ~= 'function' then return member end
            return function(first, ...)
                if first == service then return member(raw, ...) end
                return member(first, ...)
            end
        end})
        local known, previous_typeof = setmetatable({[service] = true}, {__mode = 'k'}), typeof
        typeof = function(value)
            if known[value] then return 'Instance' end
            return previous_typeof(value)
        end
        local function valid_string(value, label)
            assert(type(value) == 'string' and #value > 0 and #value <= 256 and utf8.len(value), 'INVALID_' .. label)
            return value
        end
        local function validate(value)
            local seen, count, bytes = {}, 0, 0
            local function walk(v, depth)
                count += 1
                assert(depth <= 32 and count <= 100000, 'INVALID_VALUE: structural limit')
                local kind = type(v)
                if kind == 'boolean' then return end
                if kind == 'number' then assert(v == v and math.abs(v) < math.huge, 'INVALID_VALUE: nonfinite'); return end
                if kind == 'string' then
                    bytes += #v
                    assert(utf8.len(v) and bytes <= 1048576, 'INVALID_VALUE: string encoding/size')
                    return
                end
                assert(kind == 'table' and not seen[v] and getmetatable(v) == nil, 'INVALID_VALUE: only acyclic plain tables')
                seen[v] = true
                local strings, numbers, largest = 0, 0, 0
                for key, child in next, v do
                    if type(key) == 'string' then
                        strings += 1; walk(key, depth + 1)
                    else
                        assert(type(key) == 'number' and key >= 1 and key % 1 == 0, 'INVALID_VALUE: table key')
                        numbers += 1; largest = math.max(largest, key)
                    end
                    walk(child, depth + 1)
                end
                assert(numbers == 0 or (strings == 0 and numbers == largest), 'INVALID_VALUE: mixed or sparse table')
                seen[v] = nil
            end
            assert(value ~= nil, 'INVALID_VALUE: nil is not a stored value')
            walk(value, 0)
        end
        local function request(op, body)
            if not enabled then
                local response = preview(op, body)
                if response.error then error(response.error, 3) end
                return response.result
            end
            local ticket = begin(op, body)
            assert(ticket > 0, 'PERSISTENCE_QUOTA_EXCEEDED')
            while true do
                local response = poll(ticket)
                if response.done then
                    if response.error and response.error ~= '' then error(response.error, 3) end
                    return response.result
                end
                task.wait(0.01)
            end
        end
        local function copy(value)
            if type(value) ~= 'table' then return value end
            local result = {}
            for key, child in next, value do result[key] = copy(child) end
            return result
        end
        local function key_info(record)
            if not record.exists then return nil end
            local info = record.keyInfo
            assert(info ~= nil, 'DATASTORE_KEY_INFO_UNAVAILABLE')
            local snapshot = {
                ClassName = 'DataStoreKeyInfo', Version = tostring(record.revision),
                CreatedTime = info.createdTime, UpdatedTime = info.updatedTime,
                GetMetadata = function() return copy(info.metadata) end,
                GetUserIds = function() return copy(info.userIds) end,
                IsA = function(_, class) return class == 'DataStoreKeyInfo' or class == 'Instance' end,
            }
            known[snapshot] = true
            return table.freeze(snapshot)
        end
        local function validate_annotations(user_ids, metadata)
            if user_ids ~= nil then
                assert(type(user_ids) == 'table' and getmetatable(user_ids) == nil, 'UserIds must be an integer array')
                for index, id in next, user_ids do
                    assert(type(index) == 'number' and index % 1 == 0 and index >= 1 and index <= #user_ids
                        and type(id) == 'number' and id % 1 == 0 and math.abs(id) <= 9007199254740991, 'Invalid DataStore UserIds')
                end
            end
            if metadata ~= nil then
                validate(metadata)
                assert(type(metadata) == 'table', 'Metadata must be a dictionary')
                for key in next, metadata do assert(type(key) == 'string' and #key <= 50, 'Invalid DataStore metadata key') end
            end
        end
        local function require_option(options, class)
            assert(options == nil or (typeof(options) == 'Instance' and options.ClassName == class), class .. ' expected')
        end
        function service:GetDataStore(name, scope, options)
            assert(is_server, 'DataStoreService is only available to server scripts')
            require_option(options, 'DataStoreOptions')
            valid_string(name, 'STORE')
            if scope == nil then scope = 'global' end
            local all_scopes = options and options.AllScopes
            if all_scopes then assert(scope == '', 'AllScopes requires an empty scope')
            else valid_string(scope, 'SCOPE') end
            local cache_key = #name .. ':' .. name .. scope
            if stores[cache_key] then return stores[cache_key] end
            local store = {Name = name, Scope = scope, ClassName = 'DataStore'}
            known[store] = true
            function store:IsA(class) return class == 'DataStore' or class == 'GlobalDataStore' or class == 'Instance' end
            local function address(key)
                valid_string(key, 'KEY')
                if not all_scopes then return scope, key end
                local scoped, entry = string.match(key, '^([^/]+)/(.+)$')
                return valid_string(scoped, 'SCOPE'), valid_string(entry, 'KEY')
            end
            local function read(key_scope, key)
                return request('read', {store = name, scope = key_scope, key = key, includeKeyInfo = true})
            end
            local function mutate(key, transform, remove)
                local key_scope, entry = address(key)
                for attempt = 1, 12 do
                    local old = read(key_scope, entry)
                    local value, user_ids, metadata = transform(old.value, old)
                    if not remove and value == nil then return nil end
                    if not remove then
                        validate(value)
                        validate_annotations(user_ids, metadata)
                    end
                    local ok, result = pcall(request, 'cas', {store = name, scope = key_scope, key = entry,
                        expectedRevision = old.revision, value = value, remove = remove or false, includeKeyInfo = true,
                        requestId = new_id(), userIds = user_ids, metadata = metadata})
                    if ok then
                        if remove then return old.value, key_info(old) end
                        return result.value, key_info(result)
                    end
                    if not tostring(result):find('REVISION_CONFLICT', 1, true) then error(result, 3) end
                    task.wait(math.min(attempt * 0.005, 0.05))
                end
                error('REVISION_CONFLICT: retry limit', 3)
            end
            function store:GetAsync(key, options)
                require_option(options, 'DataStoreGetOptions')
                local key_scope, entry = address(key)
                local record = read(key_scope, entry)
                return record.value, key_info(record)
            end
            function store:SetAsync(key, value, user_ids, options)
                require_option(options, 'DataStoreSetOptions')
                validate(value)
                local metadata = options and options:GetMetadata() or {}
                local _, info = mutate(key, function() return value, user_ids or {}, metadata end, false)
                return info.Version
            end
            function store:UpdateAsync(key, transform)
                assert(type(transform) == 'function', 'UpdateAsync requires a callback')
                return mutate(key, function(old, record)
                    local thread = coroutine.create(transform)
                    local ok, value, user_ids, metadata = coroutine.resume(thread, old, key_info(record))
                    if not ok then error(value, 2) end
                    if coroutine.status(thread) ~= 'dead' then
                        if coroutine.close then coroutine.close(thread) end
                        error('UpdateAsync callback cannot yield', 2)
                    end
                    return value, user_ids, metadata
                end, false)
            end
            function store:IncrementAsync(key, delta, user_ids, options)
                assert(options == nil, 'UNSUPPORTED_INCREMENT_OPTIONS')
                if delta == nil then delta = 1 end
                assert(type(delta) == 'number' and delta == delta and math.abs(delta) < math.huge, 'INVALID_INCREMENT')
                return mutate(key, function(old)
                    assert(old == nil or type(old) == 'number', 'INVALID_INCREMENT_VALUE')
                    return (old or 0) + delta, user_ids
                end, false)
            end
            function store:RemoveAsync(key)
                return mutate(key, function() return nil end, true)
            end
            stores[cache_key] = store
            return store
        end
        function service:GetOrderedDataStore(name, scope)
            assert(is_server, 'DataStoreService is only available to server scripts')
            assert(not enabled, 'UNSUPPORTED_DURABLE_ORDERED_DATASTORE')
            return raw:GetOrderedDataStore(name, scope)
        end
        game.DataStoreService = service
        game.GetService = function(self, name)
            if name == 'DataStoreService' then return service end
            return original_get(self, name)
        end
        game.FindService = function(self, name)
            if name == 'DataStoreService' then return service end
            return original_find(self, name)
        end
        game.service = game.GetService
    end
end
"""
