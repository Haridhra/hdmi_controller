"""Simple cocotb read/write test for rtl/fifo.sv (async dual-clock FIFO).

The DUT has independent write and read clock domains. Flags (o_full / o_empty)
cross domains through 2-stage gray-code synchronizers, so this test always polls
the relevant flag before driving a transfer rather than assuming a fixed latency.
"""

import logging
import random
import math
from collections import deque

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles, ReadOnly, ReadWrite

log = logging.getLogger("cocotb.fifo")

# Independent, intentionally unequal periods to exercise the CDC paths.
WR_CLK_PERIOD = 10  # ns
RD_CLK_PERIOD = 13  # ns


async def reset_dut(dut):
    """Apply an asynchronous (active-high) reset to both domains."""
    dut.i_wr_en.value = 0
    dut.i_wr_din.value = 0
    dut.i_rd_en.value = 0
    dut.i_wr_reset.value = 1
    dut.i_rd_reset.value = 1

    await ClockCycles(dut.i_wr_clk, 5)
    await ClockCycles(dut.i_rd_clk, 5)

    dut.i_wr_reset.value = 0
    dut.i_rd_reset.value = 0

    await ClockCycles(dut.i_wr_clk, 2)
    await ClockCycles(dut.i_rd_clk, 2)


async def write_word(dut, data):
    """Wait if FIFO full, otherwise push one word into the FIFO."""
    while dut.o_full.value == 1:
        await RisingEdge(dut.i_wr_clk)
        await ReadWrite()


    dut.i_wr_din.value = data
    dut.i_wr_en.value = 1
    await RisingEdge(dut.i_wr_clk)  # write fires on this edge
    dut.i_wr_en.value = 0
    dut.i_wr_din.value = 0
    await ReadWrite()


async def read_word(dut):
    """Wait if FIFO empty, otherwise pop one word from the FIFO. Returns the data."""
    while dut.o_empty.value == 1:
        await RisingEdge(dut.i_rd_clk)
        await ReadWrite()

    dut.i_rd_en.value = 1
    await RisingEdge(dut.i_rd_clk)  # rd_fire on this edge; data+valid should appear after this edge
    dut.i_rd_en.value = 0
    await ReadWrite()

    # Wait for the registered valid (1-cycle BRAM read latency).
    while dut.o_rd_valid.value == 0:
        log.info("WAITING FOR RD_VALID")
        await RisingEdge(dut.i_rd_clk)
        await ReadOnly()

    return int(dut.o_rd_dout.value)


async def monitor_reads(dut, golden_model):
    """Monitor the reads from the FIFO and compare against the golden model."""
    while True:
        await RisingEdge(dut.i_rd_clk)
        # wait for the outputs to settle
        await ReadOnly()

        if dut.o_rd_valid.value:
            expected = golden_model.popleft()
            actual = int(dut.o_rd_dout.value)
            assert actual == expected, f"FIFO mismatch: got 0x{actual:X}, expected 0x{expected:X}"


@cocotb.test()
async def fifo_post_reset_test(dut):
    """Test that the FIFO is empty and not full after reset."""
    cocotb.start_soon(Clock(dut.i_wr_clk, WR_CLK_PERIOD, unit="ns").start())
    cocotb.start_soon(Clock(dut.i_rd_clk, RD_CLK_PERIOD, unit="ns").start())

    await reset_dut(dut)

    assert dut.o_empty.value == 1, "FIFO should be empty after reset"
    assert dut.o_full.value == 0, "FIFO should not be full after reset"

    assert dut.o_rd_ptr.value == 0, "Read pointer should be 0 after reset"
    assert dut.o_wr_ptr.value == 0, "Write pointer should be 0 after reset"

    log.info("FIFO post-reset test passed")


@cocotb.test()
async def fifo_simple_read_after_write_test(dut):
    """Write a handful of words, read them back, and check value + FIFO order."""
    cocotb.start_soon(Clock(dut.i_wr_clk, WR_CLK_PERIOD, unit="ns").start())
    cocotb.start_soon(Clock(dut.i_rd_clk, RD_CLK_PERIOD, unit="ns").start())

    await reset_dut(dut)

    data_width = int(dut.DATA_WIDTH.value)

    wr_data = random.getrandbits(data_width)
    await write_word(dut, wr_data)
    log.info("wrote 0x%X", wr_data)

    rd_data = await read_word(dut)
    log.info("read  0x%X (expected 0x%X)", rd_data, wr_data)
    assert (rd_data == wr_data), f"FIFO mismatch: got 0x{rd_data:02X}, expected 0x{wr_data:02X}"

    # All data drained -> FIFO returns to empty.
    assert dut.o_empty.value == 1, "FIFO should be empty after reading all data"

    log.info("simple FIFO read/write test passed")


@cocotb.test()
async def fifo_full_empty_test(dut):
    """Test that the FIFO goes from empty to full and back to empty."""
    cocotb.start_soon(Clock(dut.i_wr_clk, WR_CLK_PERIOD, unit="ns").start())
    cocotb.start_soon(Clock(dut.i_rd_clk, RD_CLK_PERIOD, unit="ns").start())

    await reset_dut(dut)

    assert dut.o_empty.value == 1, "FIFO should be empty after reset"
    assert dut.o_full.value == 0, "FIFO should not be full after reset"

    data_width = int(dut.DATA_WIDTH.value)
    fifo_depth = int(dut.DEPTH.value)

    written = deque()

    for _ in range(fifo_depth):
        wr_data = random.getrandbits(data_width)
        await write_word(dut, wr_data)
        written.append(wr_data)
        log.info("wrote 0x%X", wr_data)

    assert dut.o_full.value == 1, "FIFO should be full after writing all data"

    for _ in range(fifo_depth):
        rd_data = await read_word(dut)
        expected = written.popleft()
        log.info("read  0x%X (expected 0x%X)", rd_data, expected)
        assert (rd_data == expected), f"FIFO mismatch: got 0x{rd_data:02X}, expected 0x{expected:02X}"

    assert dut.o_empty.value == 1, "FIFO should be empty after reading all data"

    log.info("FIFO full/empty test passed")


@cocotb.test()
async def fifo_ptr_wrap_around_test(dut):
    """Test that the FIFO pointer wraps around when it reaches the maximum value."""
    cocotb.start_soon(Clock(dut.i_wr_clk, WR_CLK_PERIOD, unit="ns").start())
    cocotb.start_soon(Clock(dut.i_rd_clk, RD_CLK_PERIOD, unit="ns").start())

    await reset_dut(dut)

    fifo_depth = int(dut.DEPTH.value)
    data_width = int(dut.DATA_WIDTH.value)

    written = deque()

    requried_num_ops_for_wrap_around = 2 * fifo_depth
    num_writes = fifo_depth - 2
    num_reads = fifo_depth - 4

    # loop of reads and writes should be LCM of num_writes and num_reads
    loops_of_writes_and_reads = math.lcm(requried_num_ops_for_wrap_around, num_writes, num_reads)

    log.info("Required number of operations for wrap around: %d", requried_num_ops_for_wrap_around)
    log.info("Number of writes: %d", num_writes)
    log.info("Number of reads: %d", num_reads)
    log.info("Loops of writes and reads: %d", loops_of_writes_and_reads)

    for _ in range(loops_of_writes_and_reads):
        for _ in range(num_writes):
            if (int(dut.o_full.value) == 0):
                prev_wr_ptr = int(dut.o_wr_ptr.value)
                wr_data = random.getrandbits(data_width)
                await write_word(dut, wr_data)
                written.append(wr_data)
                wr_ptr = int(dut.o_wr_ptr.value)
                assert wr_ptr == (prev_wr_ptr + 1) % (2 * fifo_depth), \
                    "Write pointer should increment by 1, and wrap around after 2 * fifo_depth number of writes"
                # log.info("wrote 0x%X", wr_data)
            else:
                log.info("FIFO is full, cannot write")
                break


        for _ in range(num_reads):
            if (int(dut.o_empty.value) == 0):
                prev_rd_ptr = int(dut.o_rd_ptr.value)
                rd_data = await read_word(dut)
                expected = written.popleft()
                rd_ptr = int(dut.o_rd_ptr.value)
                assert rd_ptr == (prev_rd_ptr + 1) % (2 * fifo_depth), \
                    "Read pointer should increment by 1, and wrap around after 2 * fifo_depth number of reads"
                # log.info("read  0x%X (expected 0x%X)", rd_data, expected)
                assert (rd_data == expected), f"FIFO mismatch: got 0x{rd_data:02X}, expected 0x{expected:02X}"
            else:
                log.info("FIFO is empty, cannot read")
                break

    log.info("FIFO pointer wrap around test passed")


async def fifo_run_random_traffic(dut, wr_period, rd_period, num_iters):
    """Drive randomised concurrent reads/writes and verify data via a scoreboard.

    monitor_reads is the sole consumer: it pops/compares on every o_rd_valid.
    A word is pushed to the scoreboard only when a write actually fires
    (i_wr_en && !o_full, sampled before the edge to match wr_fire in the RTL).
    Parameterised on the clock periods so the same scenario can stress the
    near-empty and near-full gray-code boundaries with different clock ratios.
    """
    cocotb.start_soon(Clock(dut.i_wr_clk, wr_period, unit="ns").start())
    cocotb.start_soon(Clock(dut.i_rd_clk, rd_period, unit="ns").start())

    await reset_dut(dut)

    fifo_depth = int(dut.DEPTH.value)
    data_width = int(dut.DATA_WIDTH.value)

    golden_model = deque()

    cocotb.start_soon(monitor_reads(dut, golden_model))

    for _ in range(num_iters):
        rd_en = random.choice([0, 1])
        wr_en = random.choice([0, 1])

        dut.i_rd_en.value = rd_en
        dut.i_wr_en.value = wr_en

        wr_data = random.getrandbits(data_width)
        dut.i_wr_din.value = wr_data

        await ReadOnly()
        will_write = bool(wr_en) and (int(dut.o_full.value) == 0)

        await RisingEdge(dut.i_wr_clk)
        await ReadWrite()

        if will_write:
            golden_model.append(wr_data)
            # Overflow tripwire. The scoreboard tracks written-but-not-yet-
            # checked words; it lags true occupancy by at most one entry,
            # because monitor_reads pops on the registered o_rd_valid (one read
            # clock after the read fires). So depth + 1 is the legitimate
            # maximum -- anything beyond means the full flag let an over-write
            # through.
            assert len(golden_model) <= fifo_depth + 1, \
                f"Overflow: scoreboard holds {len(golden_model)} entries, exceeds depth {fifo_depth}"

    # Stop writing so no new data enters the FIFO during drain.
    dut.i_wr_en.value = 0

    # monitor_reads is the sole consumer/checker. Enable reads and let it
    # pop + compare until everything written has been drained.
    dut.i_rd_en.value = 1
    drain_guard = 100 + 4 * len(golden_model)
    for _ in range(drain_guard):
        await RisingEdge(dut.i_rd_clk)
        if len(golden_model) == 0:
            break
    else:
        assert False, f"FIFO did not drain: {len(golden_model)} words never read back"

    # Wait for outputs to settle, then confirm the FIFO is empty.
    await ReadOnly()
    assert int(dut.o_empty.value) == 1, "FIFO should be empty after reading all data"


@cocotb.test()
async def fifo_random_read_write_test(dut):
    """Randomised concurrent traffic with balanced (10 ns / 13 ns) clocks."""
    await fifo_run_random_traffic(dut, WR_CLK_PERIOD, RD_CLK_PERIOD, 100000)
    log.info("FIFO random read/write test passed")


@cocotb.test()
async def fifo_random_read_fast_test(dut):
    """Consumer-starved corner: read clock >> write clock, FIFO mostly empty."""
    await fifo_run_random_traffic(dut, wr_period=29, rd_period=7, num_iters=50000)
    log.info("FIFO random read-fast (mostly-empty) test passed")


@cocotb.test()
async def fifo_random_write_fast_test(dut):
    """Producer-starved corner: write clock >> read clock, FIFO mostly full."""
    await fifo_run_random_traffic(dut, wr_period=7, rd_period=29, num_iters=50000)
    log.info("FIFO random write-fast (mostly-full) test passed")


@cocotb.test()
async def fifo_overflow_underflow_test(dut):
    """Back-pressure: pointers must not advance past full (write) or empty (read)."""
    cocotb.start_soon(Clock(dut.i_wr_clk, WR_CLK_PERIOD, unit="ns").start())
    cocotb.start_soon(Clock(dut.i_rd_clk, RD_CLK_PERIOD, unit="ns").start())

    await reset_dut(dut)

    data_width = int(dut.DATA_WIDTH.value)
    fifo_depth = int(dut.DEPTH.value)

    # ---- Overflow protection: fill to full, then keep asserting i_wr_en. ----
    for _ in range(fifo_depth):
        await write_word(dut, random.getrandbits(data_width))

    # write_word leaves us settled in the ReadWrite phase, so these reads are valid.
    assert dut.o_full.value == 1, "FIFO should be full after writing depth words"
    wr_ptr_at_full = int(dut.o_wr_ptr.value)

    dut.i_wr_en.value = 1
    dut.i_wr_din.value = random.getrandbits(data_width)
    for _ in range(6):
        await RisingEdge(dut.i_wr_clk)
        await ReadWrite()
        assert dut.o_full.value == 1, "FIFO must stay full under write back-pressure"
        assert int(dut.o_wr_ptr.value) == wr_ptr_at_full, \
            "Write pointer must not advance while FIFO is full (overflow protection)"
    dut.i_wr_en.value = 0
    await ReadWrite()

    # ---- Drain back to empty. ----
    for _ in range(fifo_depth):
        await read_word(dut)

    assert dut.o_empty.value == 1, "FIFO should be empty after draining all data"
    rd_ptr_at_empty = int(dut.o_rd_ptr.value)

    # ---- Underflow protection: keep asserting i_rd_en while empty. ----
    await RisingEdge(dut.i_rd_clk)  # leave the ReadOnly phase before driving
    dut.i_rd_en.value = 1
    for _ in range(6):
        await RisingEdge(dut.i_rd_clk)
        await ReadWrite()
        assert dut.o_empty.value == 1, "FIFO must stay empty under read back-pressure"
        assert int(dut.o_rd_ptr.value) == rd_ptr_at_empty, \
            "Read pointer must not advance while FIFO is empty (underflow protection)"
        assert dut.o_rd_valid.value == 0, "o_rd_valid must not assert on an empty read"
    dut.i_rd_en.value = 0
    await ReadWrite()

    log.info("FIFO overflow/underflow back-pressure test passed")


@cocotb.test()
async def fifo_rd_valid_timing_test(dut):
    """o_rd_valid must pulse exactly one cycle per fired read, and never when empty."""
    cocotb.start_soon(Clock(dut.i_wr_clk, WR_CLK_PERIOD, unit="ns").start())
    cocotb.start_soon(Clock(dut.i_rd_clk, RD_CLK_PERIOD, unit="ns").start())

    await reset_dut(dut)

    data_width = int(dut.DATA_WIDTH.value)

    # No read can fire while empty -> valid must never assert.
    dut.i_rd_en.value = 1
    for _ in range(5):
        await RisingEdge(dut.i_rd_clk)
        await ReadWrite()
        assert dut.o_rd_valid.value == 0, "o_rd_valid asserted while empty (no read should fire)"
    dut.i_rd_en.value = 0
    await ReadWrite()

    # Load two known words.
    test_vals = [random.getrandbits(data_width) for _ in range(2)]
    for v in test_vals:
        await write_word(dut, v)

    # Wait out the empty-flag CDC latency.
    while dut.o_empty.value == 1:
        await RisingEdge(dut.i_rd_clk)
        await ReadWrite()

    # Fire exactly one read pulse.
    dut.i_rd_en.value = 1
    await RisingEdge(dut.i_rd_clk)  # read fires on this edge
    dut.i_rd_en.value = 0
    await ReadOnly()
    assert dut.o_rd_valid.value == 1, "o_rd_valid should assert for the fired read"
    assert int(dut.o_rd_dout.value) == test_vals[0], \
        f"data mismatch: got 0x{int(dut.o_rd_dout.value):X}, expected 0x{test_vals[0]:X}"

    # Exactly one cycle wide: with no new read, it must deassert next cycle.
    await RisingEdge(dut.i_rd_clk)
    await ReadOnly()
    assert dut.o_rd_valid.value == 0, "o_rd_valid must be high for exactly one cycle per read"

    log.info("FIFO o_rd_valid timing test passed")


@cocotb.test()
async def fifo_mid_traffic_reset_test(dut):
    """Asserting both resets mid-traffic must return pointers/flags to reset state."""
    cocotb.start_soon(Clock(dut.i_wr_clk, WR_CLK_PERIOD, unit="ns").start())
    cocotb.start_soon(Clock(dut.i_rd_clk, RD_CLK_PERIOD, unit="ns").start())

    await reset_dut(dut)

    data_width = int(dut.DATA_WIDTH.value)

    # Build up some state so the pointers are non-zero / FIFO non-empty.
    for _ in range(4):
        await write_word(dut, random.getrandbits(data_width))

    # write_word leaves us settled in the ReadWrite phase.
    assert int(dut.o_wr_ptr.value) != 0, "precondition: write pointer should have advanced"

    # Assert reset on both domains mid-traffic.
    dut.i_wr_en.value = 0
    dut.i_rd_en.value = 0
    dut.i_wr_reset.value = 1
    dut.i_rd_reset.value = 1
    await ClockCycles(dut.i_wr_clk, 3)
    await ClockCycles(dut.i_rd_clk, 3)
    dut.i_wr_reset.value = 0
    dut.i_rd_reset.value = 0
    await ClockCycles(dut.i_wr_clk, 2)
    await ClockCycles(dut.i_rd_clk, 2)

    await ReadOnly()
    assert int(dut.o_wr_ptr.value) == 0, "write pointer should be 0 after mid-traffic reset"
    assert int(dut.o_rd_ptr.value) == 0, "read pointer should be 0 after mid-traffic reset"
    assert dut.o_full.value == 0, "FIFO should not be full after reset"
    assert dut.o_empty.value == 1, "FIFO should be empty after reset"

    log.info("FIFO mid-traffic reset test passed")


@cocotb.test()
async def fifo_reset_skew_test(dut):
    """Release the two (independent) resets at different times, then verify operation."""
    cocotb.start_soon(Clock(dut.i_wr_clk, WR_CLK_PERIOD, unit="ns").start())
    cocotb.start_soon(Clock(dut.i_rd_clk, RD_CLK_PERIOD, unit="ns").start())

    # Hold both domains in reset.
    dut.i_wr_en.value = 0
    dut.i_wr_din.value = 0
    dut.i_rd_en.value = 0
    dut.i_wr_reset.value = 1
    dut.i_rd_reset.value = 1
    await ClockCycles(dut.i_wr_clk, 5)
    await ClockCycles(dut.i_rd_clk, 5)

    # Release write reset first, let it run, then release read reset (skew).
    dut.i_wr_reset.value = 0
    await ClockCycles(dut.i_wr_clk, 6)
    dut.i_rd_reset.value = 0
    await ClockCycles(dut.i_wr_clk, 3)
    await ClockCycles(dut.i_rd_clk, 3)

    await ReadOnly()
    assert int(dut.o_wr_ptr.value) == 0, "write pointer should be 0 after skewed reset"
    assert int(dut.o_rd_ptr.value) == 0, "read pointer should be 0 after skewed reset"
    assert dut.o_full.value == 0, "FIFO should not be full after skewed reset"
    assert dut.o_empty.value == 1, "FIFO should be empty after skewed reset"

    # Confirm the FIFO is functional after a skewed reset release.
    await RisingEdge(dut.i_wr_clk)  # leave the ReadOnly phase before driving
    data_width = int(dut.DATA_WIDTH.value)
    wr_data = random.getrandbits(data_width)
    await write_word(dut, wr_data)
    rd_data = await read_word(dut)
    assert rd_data == wr_data, \
        f"post-skew-reset mismatch: got 0x{rd_data:02X}, expected 0x{wr_data:02X}"

    log.info("FIFO reset-skew test passed")
