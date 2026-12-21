local assert = require("tests.assertions")
local RingBuffer = require("core.ring_buffer")

local M = {}

function M.preserves_order_and_overwrites_at_capacity()
	local rb = RingBuffer.new(3)
	rb:push("a")
	rb:push("b")
	rb:push("c")
	assert.eq(rb:count(), 3)
	rb:push("d")
	assert.eq(rb:count(), 3)
	local items = rb:to_array()
	assert.eq(#items, 3)
	assert.eq(items[1], "b")
	assert.eq(items[2], "c")
	assert.eq(items[3], "d")
end

function M.last_n_returns_tail_in_chronological_order()
	local rb = RingBuffer.new(256)
	for i = 1, 300 do
		rb:push(i)
	end
	assert.eq(rb:count(), 256)
	local tail = rb:last_n(4)
	assert.eq(#tail, 4)
	assert.eq(tail[1], 297)
	assert.eq(tail[4], 300)
end

function M.rejects_invalid_capacity()
	assert.throws(function()
		RingBuffer.new(0)
	end)
	assert.throws(function()
		RingBuffer.new(-5)
	end)
	assert.throws(function()
		RingBuffer.new(math.huge)
	end)
	assert.throws(function()
		RingBuffer.new(0 / 0)
	end)
end

function M.last_n_edges_and_clear()
	local rb = RingBuffer.new(4)
	assert.eq(#rb:last_n(0), 0)
	assert.eq(#rb:last_n(5), 0)
	rb:push(1)
	rb:push(2)
	assert.eq(#rb:last_n(99), 2)
	rb:clear()
	assert.eq(rb:count(), 0)
	assert.eq(#rb:to_array(), 0)
end

return M
