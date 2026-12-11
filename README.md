# Nonlocal vdW with NON_LOCAL CUTOFF: "G vector not found" on several MPI ranks

Benchmark for the CP2K pull request that fixes the abort `G vector not found` (pw_grid_sort in `src/pw/pw_grids.F`) for nonlocal van der Waals functionals with `&NON_LOCAL` `CUTOFF` and 2 or more MPI ranks. Fix: `fix.patch`.

Versions: current CP2K master 2751791e47 (module-independent build on Otus, PC2 Paderborn) and the same with `fix.patch`; `pw_grids.F` is unchanged up to the current master 670a4275eb.

## Ar scan (`ar_scan/`)

Ar cell of the regtest `tests/QS/regtest-rVV10/Ar_energy.inp` (rVV10, MGRID CUTOFF 180 Ry) in four cells (5.31³ Å, 4.90×5.31×5.52 Å, 5.31×5.31×5.52 Å, 4.90³ Å) × NON_LOCAL CUTOFF 100/150/250 Ry × 1, 2, 3, 4 MPI ranks = 48 runs per version. Total energies of all runs: `ar_scan/ar_scan.txt`. The current master stops in 15 of 48 runs (all with 2 or more ranks), the fix in none; the fix gives the 1-rank energy to 4e-14 Ha.

## Crystals (`crystals/`)

Set fixed before the runs: graphite, h-BN, MoS₂, PtS₂, GaS, Bi₂Se₃ × optB88-vdW and r2SCAN+rVV10 × MGRID CUTOFF 400, 500, ..., 1000 Ry × NON_LOCAL CUTOFF equal to MGRID CUTOFF and half of it = 168 single-point energies, 4 MPI ranks each (`crystals/master/<case>/sp.inp`, farm script `crystals/run_farm.sbatch`).

- Current CP2K master: 157 of 168 finish, 9 stop with `G vector not found`, 2 (r2SCAN+rVV10 h-BN at 800 and 1000 Ry) stop with `SCF run NOT converged`.
- Fix: run on the 11 inputs that stop with the current master. The 9 `G vector not found` cases finish; the 2 h-BN SCF failures stay (they do not depend on the grid distribution).

Table of all test cases: `table_crystals.md` (script `make_table.py`), total energies in Ha.
