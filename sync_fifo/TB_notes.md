# Sync FIFO testbench notes

## Status
Smoke test passing: one write, one read, one idle cycle.
Write and read confirmed by manual inspection.
No monitor or scoreboard yet.
Tool: Verilator 5.044 on EDA Playground (--binary --trace-vcd).

## Components
- fifo_txn: one cycle of stimulus, with fields reserved for
  responses, and a print method.
- syncff_if: groups the DUT signals.
- generator: creates three directed items: write FF, read, idle.
- driver: applies one item per falling edge.
- top_tb: clock, DUT, reset, handle wiring, clock-edge display.

The generator and driver share a typed mailbox and an event
that the driver triggers after the last item.

## Expected timeline
| ns | Event |
|----|-------|
| 5  | Reset sampled |
| 6  | Reset released, items queued |
| 10 | Write driven |
| 15 | Write accepted |
| 20 | Read driven |
| 25 | Read accepted |
| 30 | Idle driven, done event |
| 60 | Finish |

## Observed
- Log: wr_en = 1 and wr_data = FF at 15 ns.
- Waveform: wptr moved to 1 and fifo_mem[0] = FF at 15 ns.
- Waveform: rd_data = FF after the read at 25 ns, still held
  at 35 ns.

## Commented-out code
The interface holds driver and monitor clocking blocks and
three modports. I disabled them to get a plain version working
first, and will restore them in a later commit.

## Why the always block displays signals
The waveform showed wr_data and wr_en as 0 although the write
reached memory. I print them, with rd_data, at each rising edge
to see live values. I suspect a Verilator tracing issue with
signals driven through a virtual interface (see Verilator
issue 5044).

## Lessons learnt
- Verilator needs typed mailboxes.
- Handles must be connected before run is called.
- A delay in the main initial block delays everything after it.
- A new object's default does not change a pin unless the
  driver drives it: wr_data stays FF after the first item.
- Nonblocking assignments in initial blocks raise INITIALDLY
  warnings in Verilator.

## Known limitations
- Driver handles exactly three items.
- Transaction flags are 2-state and not yet sampled from the DUT.

## Next steps
1. Driver loop and a clean end-of-test.
2. Monitor and scoreboard with a reference queue.
3. Fill, overflow, underflow, simultaneous and wraparound tests.
4. Randomization and constraints.
5. Clocking blocks and modports.
6. Assertions and functional coverage.
