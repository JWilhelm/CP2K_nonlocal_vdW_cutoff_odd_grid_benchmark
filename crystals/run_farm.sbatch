#!/bin/bash
# Farm of CP2K runs on Otus nodes (0157): <nodes> x 192 / (<ranks> x <threads>) workers take "<directory> <input> <ranks>" lines from <queue file>
# (claimed with mkdir <stem>.claim) and run each with srun --exact (MPI only). Several jobs may work on the same queue file.
# Success: <input stem>.done next to the output; failed lines are appended to <queue file>.failed (to rerun them, remove
# their <stem>.claim directories; zpc.py pending does this). A claim stores the Slurm job ID; claims of jobs that no longer
# run (walltime) are taken over by the next worker.
# CP2K_EXE (environment, optional): other CP2K binary. Default: cp2k_fixed.sh of runtime_fix_xc_cellref (fix of the XC CELL_REF bug
# of the CP2K/2026.2 module with USE_FINER_GRID; the module binary gave wrong NaCl r2SCAN energies when CP2K_EXE was not set, 4 Dec 2026)
# Usage: sbatch -p normal -A hpc-prf-dyncrys -t <time> -J <name> [-N <nodes>] run_farm.sbatch <queue file> <ranks> [<threads>, default 1]
# A run with <ranks> x <threads> > 192 spans several nodes: the 12 A rare-gas supercells at 1600 Ry with the finer XC grid need
# ~0.8-1 TB (2 Dec 2026), so they run with -N 2 and 192 ranks x 2 threads on two normal nodes.
# Memory is shared evenly over the 192 cores, so a rank gets <threads> x (node memory / 192): on normal nodes (730 GB) 192 ranks
# give 3.4 GB per rank, which the 12 A Bi2Te3 supercell exceeded (3.7 GB, 1 Dec 2026); 96 ranks x 2 threads give 6.8 GB.
#SBATCH -N 1
#SBATCH --exclusive
#SBATCH --ntasks-per-node=192
#SBATCH --mem=0
module load chem CP2K/2026.2-foss-2025b-cpu >/dev/null 2>&1
export CP2K_DATA_DIR=/scratch/hpc-prf-metdyn/eprop2d1_Jan/54_Claude/gw_p43_rpa_rirs_small_cell_full_kp/0000_build_otus_forces/source/data
QUEUE=$(readlink -f $1)
RANKS=$2
THREADS=${3:-1}
export OMP_NUM_THREADS=$THREADS OPENBLAS_NUM_THREADS=1 OMP_PLACES=cores OMP_PROC_BIND=close OMP_STACKSIZE=256M
# OMP_STACKSIZE: RbF 12 A supercell at CUTOFF 2400 (finest grid 1000^3) crashed with SIGSEGV with 2 threads per rank and the
# default thread stack (1 Dec 2026)
MEM_PER_CPU=$(( $(free -m | awk '/Mem:/{print $2}') * 9 / 10 / 192 ))  # node memory shared evenly (hugemem 3 TB, normal 730 GB)
worker() {
  # every worker reads the whole queue file and claims a run with mkdir <stem>.claim (atomic on GPFS, across nodes); the
  # earlier flock + sed -i on the queue file lost lines when jobs on two nodes started together. The file is read again
  # until a pass finds nothing left to claim, so lines appended while the job runs are taken as well
  while true; do
    claimed=0
    while read -r dir inp ranks; do
      stem=${inp%.inp}
      [ -f $dir/$stem.done ] && continue
      # the loop reads the queue file as it was at the start of the pass: skip lines removed from it since then
      grep -qxF "$dir $inp $ranks" $QUEUE || continue
      if ! mkdir $dir/$stem.claim 2>/dev/null; then
        # claim of a job that ended (walltime) before the run finished: take it over. Only the worker that creates
        # <stem>.takeover.<owner> (mkdir is atomic) replaces the claim; a plain mv of the claim let two workers that
        # started together both take it over and run the same input into one output (q80, 3 Dec 2026)
        owner=$(cat $dir/$stem.claim/job 2>/dev/null)
        [ -n "$owner" ] && ! squeue -h -j $owner 2>/dev/null | grep -q . || continue
        mkdir $dir/$stem.takeover.$owner 2>/dev/null || continue
        rm -rf $dir/$stem.claim
        mkdir $dir/$stem.claim 2>/dev/null || continue
      fi
      echo $SLURM_JOB_ID > $dir/$stem.claim/job
      claimed=1
      # CP2K appends to an existing output file, and the PROGRAM ENDED check below would then also see an earlier run:
      # move an output of an earlier run (other binary, or a run cut at the walltime) aside (3 Dec 2026)
      [ -f $dir/$stem.out ] && mv $dir/$stem.out $dir/$stem.out.before_job$SLURM_JOB_ID
      (cd $dir && srun --exact -N $NODES_PER_RUN -n $RANKS -c $THREADS --mem-per-cpu=${MEM_PER_CPU}M ${CP2K_EXE:-/scratch/hpc-prf-metdyn/eprop2d1_Jan/54_Claude/gw_p43_rpa_rirs_small_cell_full_kp/0000_build_otus_master/runtime_fix_xc_cellref/cp2k_fixed.sh} -i $inp -o $stem.out > $stem.log 2>&1 < /dev/null)
      # no output: the step was not started (job ending at its walltime); release the claim and stop this worker
      if [ ! -f $dir/$stem.out ]; then rm -rf $dir/$stem.claim; return; fi
      if grep -q "PROGRAM ENDED" $dir/$stem.out; then touch $dir/$stem.done; rm -rf $dir/$stem.takeover.*; else echo "$dir $inp $ranks" >> $QUEUE.failed; fi
    done < $QUEUE
    [ $claimed = 0 ] && return
  done
}
NODES_PER_RUN=$(( (RANKS * THREADS + 191) / 192 ))
for i in $(seq $((SLURM_NNODES * 192 / (RANKS * THREADS)))); do worker & sleep 2; done
wait
