# Testbench screenshots

ModelSim wave windows at 900 px wide (7.5 in at 120 dpi), with leaf signal names and 11 pt text.
Each testbench is self-checking. Its `*_transcript.png` shows the `$error` messages, or none if it passed.
Unit testbenches use a 100 ps clock, and DE1_SoC_tb uses 20 ns (50 MHz). `#1` checks between clock edges
appear in the "zoom" shots, whose ranges are only a few ps wide.

## synchronizer_tb
- **1–2 two_clock_delay**: a 4-bit count on `in_async` appears on `out_sync` exactly two clocks later (two-flip-flop synchronizer, req. 40).

## edge_detector_tb
- **1–2 rise_and_fall**: the rising-edge detector `out_rise` and the falling-edge detector `out_fall` each pulse for one clock per edge of `in`, and not while `in` is held (req. 34, 39). `rise_ps` and `fall_ps` show the LOW/RISE/HIGH/FALL states.

## input_conditioner_tb
- **1 switch_sync**: reset (SW[8]), mode (SW[9]) and note_in (SW[6:0]) follow the switches two clocks later; note_in goes 85, then 42 (req. 1–3, 40).
- **2 key0_latency**: pressing KEY0 (active low) produces one `key_pulse[0]` three clocks later: two synchronizer flops plus edge detection.
- **3 key0_held**: KEY0 held for 20 clocks gives one pulse, and releasing it gives none (req. 34).
- **4 keys_1_to_3**: the same for KEY1–KEY3. Each press produces exactly one pulse on its own bit.
- **5 short_press_and_reset**: a one-clock KEY1 press still gives one pulse. KEY2 held through a reset gives no pulse when reset is released.

## step_tick_generator_tb (tick_cycles = 9)
- **1 first_tick**: no ticks while paused. After `playing` rises, the FSM goes S_IDLE→S_COUNT, `count` runs 0–9, and `step_tick` pulses for one clock (req. 26, 39).
- **2 tick_period**: ticks are 10 clocks (tick_cycles + 1) apart.
- **3 stop_mid_count**: when `playing` drops mid-count, the FSM returns to S_IDLE, the counter clears, and no ticks follow.
- **4 restart_fresh_count**: restarting playback counts from 0, not from the leftover count, so the first tick comes after a full period.
- **5 tick_gated_and_reset**: dropping `playing` in the tick cycle suppresses `step_tick` in that same cycle. A reset mid-count clears the counter.
- **6 count_after_reset**: after the reset, the next tick comes after a full period.

## gate_tb (length_cycles = 6)
- **1–2 open_6_clocks**: after `restart`, `gate_open` stays high for exactly 6 clocks, then stays low (75 % note length, req. 29).
- **3 retrigger_hold_reset_a**: a restart while the gate is open starts a fresh 6-clock length.
- **4 retrigger_hold_reset_b**: holding `restart` high (playback stopped) keeps the count at 0 with the gate open.
- **5 retrigger_hold_reset_c**: after release, the gate closes after 6 clocks. The reset at the end reopens it.

## step_sequencer_datapath_tb
- **1 counter_wrap**: reset gives step 0; 5 increments give 5; the count holds with no enable; 2 decrements give 3; incr wins over decr.
- **2 count_down_and_note_mux**: counting down wraps 0→127 and counting up wraps 127→0 (req. 28). Reset from step 9 gives 0.
- **3 note_mux_zoom**: `note_out` = `note_in` (99) when `note_en` = 1 (write a note) and the stored `current_note` (10) when 0 (rest) (req. 7, 8).

## step_sequencer_controller_tb
- **1 pause_play**: after reset the controller is in S_PAUSE and ignores ticks and edit buttons. play_toggle moves it to S_PLAY, where each `step_tick` gives `incr_step` and edit buttons are ignored. play_toggle pauses it again (req. 4, 22).
- **2 edit_mode**: in S_PLAY, mode=1 moves to S_EDIT and stops playback. mode=0 returns to S_PAUSE, not S_PLAY. A reset while playing gives S_PAUSE (req. 22, 24, 25, 27).
- **3 edit_outputs_zoom**: in S_EDIT, step_tick is ignored; next→`incr_step`, prev→`decr_step`, add→`write_note` with `note_en`=1, delete→`write_note` with `note_en`=0; play_toggle is ignored (req. 7–10).

## step_sequencer_tb (controller + datapath)
- **1 play_pause**: 3 ticks while playing advance to step 3. While paused, ticks do nothing.
- **2 hold_step**: resuming continues from step 3→4. Edit mode and the return to play both hold step 4, and the sequencer comes back paused (req. 22–25).
- **3 edit_write_delete**: in edit mode, next/prev step 5→0→127 (wrap), then back to 0 (req. 9, 10, 28).
- **4 edit_navigate**: playback wraps 127→0; a reset while playing returns to step 0, paused (req. 27, 28).
- **5 write_delete_zoom**: add_note writes note 64 with `note_en`=1. delete_note writes the stored note 40 with `note_en`=0, i.e. a rest (req. 7, 8).

## transposer_datapath_tb
- **1 clear_and_direction**: reset clears the step counter, and `incr_step` counts it up.
- **2 overflow_at_127**: `overflow` is high only at step 127. The counter holds without `incr_step`, and `clr_counter` clears it even with `incr_step` high.
- **3 direction_latch**: `dir_up` is loaded only on `load_direction`; changing `up` afterward has no effect.
- **4 up_clamp_zoom**: transposing up, every note n gives n+1, and 127 stays 127 (req. 32).
- **5 down_clamp_zoom**: transposing down, n gives n−1, and 0 stays 0 (req. 32).

## transposer_controller_tb
- **1 start_a**: `start` in S_IDLE gives `clr_counter` and `load_direction` in the same cycle (Mealy), then S_READ (busy only), then S_WRITE (`incr_step` and `write_note` together). A second `start` while busy is ignored, and `overflow` in S_READ is ignored.
- **2 start_b**: `overflow` in S_WRITE returns the controller to S_IDLE (busy drops); then the next `start` arrives.
- **3–4 read_write_loop**: a full pass driven by a model counter alternates S_READ/S_WRITE, with `write_note` == `incr_step` throughout.
- **5–6 overflow_to_idle**: the pass ends at step 127 after 256 busy cycles and 128 writes (checked in the transcript), and the controller returns to S_IDLE.
- **7–8 after_pass**: a new pass starts; a reset in the middle returns the controller to S_IDLE.

## transposer_tb (controller + datapath + RAM model with 1-cycle read latency)
- **1–2 start_up_pass**: start with up=1. Each step is read (S_READ), then written as note+1 (S_WRITE); `note_out` is `note_in` + 1 (req. 5).
- **3 second_start_ignored**: a `start` pulse in the middle of the pass does not restart it.
- **4–5 end_of_up_pass**: steps 124–127. Note 127 clamps to 127, and the transposer returns to S_IDLE after 256 busy cycles (req. 32).
- **6–7 start_of_down_pass**: the down pass writes note−1. The transcript confirms that all 128 steps are correct, the note/rest bits are unchanged, and nothing is written while idle.

## step_memory_tb (block RAM, two ports)
- **1 write_and_readback**: port A writes step 5 = note 60 and reads it back one clock later. Port B writes step 10 = rest with note 72, and port A reads it. Port A reads step 5 in the same cycle port B writes step 20 (req. 18–20).
- **2 fill_all_steps**: port B writes all 128 steps with note 127−i and note/rest bit i[0].
- **3 readback_all_steps**: port A reads them back with one cycle of latency; all 8 bits are stored at every step.

## square_wave_generator_tb
- **1 note_off_then_on**: with note_on=0 the output is 0. The phase holds while `audio_tick`=0 and advances by the tuning word on a tick. With note_on=1 the output is ±1048576 (2^20 = −18 dBFS, req. 36).
- **2 note_69_period**: note 69 has a period of about 109 samples, i.e. 48000/109 ≈ 440 Hz.
- **3 note_127_period**: note 127 has a period of about 3.8 samples (12.5 kHz).
- **4 all_notes**: notes 0, 21, 60, 69, 70, 108 and 127 are each run for 48000 samples. The transcript confirms that each frequency is within 1 Hz of 440·2^((n−69)/12) (req. 35).

## DE1_SoC_tb (full system; TICK = 299, GATE = 225 clocks; audio stub ticks every 10 clocks)
- **1 reset_and_mode**: SW[8] reset gives step 0, paused, with the RAM keeping its song. SW[9] enters edit mode. **LEDR0 is X: requirement 37 fails** because LEDR is undriven.
- **2 edit_keys**: in edit mode, KEY0 writes SW[6:0] to the current step, KEY1/KEY2 move to the next/previous step, and KEY3 marks a rest.
- **3 long_press_once**: a key held for thousands of clocks acts exactly once (req. 34).
- **4 first_step**: play starts and step 0 plays immediately with a full-length note (req. 30).
- **5 steps_0_to_3**: steps advance every 300 clocks. The note sounds for 225 clocks (75 %), and rests are silent (req. 26, 29, 31). The one-clock `note_on` blip at a step boundary comes from the RAM's 1-cycle read latency.
- **6 pause_edit_hold**: pausing holds the step. Edit mode stops playback, and returning to play mode leaves it paused at the same step (req. 22–25).
- **7 wrap_127_to_0**: playback wraps from step 127 to 0 (req. 28).
- **8 four_transposes**: four KEY1/KEY2 transposes, each a 256-clock `transposer_busy` pass over all 128 steps (req. 5, 6, 32).
- **9 transpose_detail**: the start of one pass, with `write_note_trans` and `step_num_trans` stepping through the memory.
- **10 transpose_while_playing**: a transpose during playback; the sequencer keeps reading while the transposer writes (req. 19, 33).
- **11 req21_write_during_busy** and **12 req21_zoom**: an edit-mode write (`write_note_seq`) while `transposer_busy` is high. **Requirement 21 fails**: the sequencer's write is not blocked.
- **13 reset**: a reset while playing returns to step 0, paused (req. 27).
