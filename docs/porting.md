# Minimal architecture experiment

Branch `experiment/rv32e-minimal` replaces the previous pipeline with a multicycle RV32E core and retains its PSRAM controller and Tiny Tapeout pin wrapper. The original branch remains available separately.

The design removes M/A/C, S/U privilege, PMP, counters, caches, predictor, forwarding/hazard machinery and large UART FIFO. It adds a synchronized GPIO input for software-driven Ethernet SPI and a one-shot timer. External RAM and the network controller remain outside the ASIC.

The selected footprint in `info.yaml` remains below the original 18-tile ceiling. A selected footprint does not establish routing or signoff success. Experimental results belong to local artifacts and the accompanying report; no benchmark numbers are placed in the README.
