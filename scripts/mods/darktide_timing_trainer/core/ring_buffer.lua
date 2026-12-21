--- Fixed-capacity circular buffer for bounded diagnostics memory (INV-8, OBS-1).

local validators = require("core.validators")

local RingBuffer = {}
RingBuffer.__index = RingBuffer

--- Construct a new ring buffer with strict positive finite integer capacity.
-- @param capacity number Finite integer >= 1
function RingBuffer.new(capacity)
	if not validators.is_finite_number(capacity) or capacity < 1 or math.floor(capacity) ~= capacity then
		error("RingBuffer capacity must be a positive finite integer")
	end
	return setmetatable({
		_capacity = capacity,
		_items = {},
		_head = 1, -- index of oldest item when full
		_count = 0,
	}, RingBuffer)
end

--- Push an entry in O(1), overwriting the oldest entry when full.
function RingBuffer:push(entry)
	if self._count < self._capacity then
		local idx = ((self._head + self._count - 1) % self._capacity) + 1
		self._items[idx] = entry
		self._count = self._count + 1
	else
		self._items[self._head] = entry
		self._head = (self._head % self._capacity) + 1
	end
end

--- Current number of stored entries (<= capacity).
function RingBuffer:count()
	return self._count
end

--- Return all stored entries in chronological order (oldest -> newest).
function RingBuffer:to_array()
	local out = {}
	for i = 1, self._count do
		local idx = ((self._head + i - 2) % self._capacity) + 1
		out[i] = self._items[idx]
	end
	return out
end

--- Return up to the last `n` entries in chronological order.
function RingBuffer:last_n(n)
	if n <= 0 or self._count == 0 then
		return {}
	end
	local take = math.min(n, self._count)
	local skip = self._count - take
	local out = {}
	for i = 1, take do
		local idx = ((self._head + skip + i - 2) % self._capacity) + 1
		out[i] = self._items[idx]
	end
	return out
end

--- Clear all stored entries and reset indices.
function RingBuffer:clear()
	self._items = {}
	self._head = 1
	self._count = 0
end

return RingBuffer
