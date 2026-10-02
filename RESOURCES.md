# Resource Usage

I initially requested 8 CPUs, 16 GB memory, and 20 minutes for each per-sample job. I measured the actual resource usage using `sacct` and `seff` and compared the performance with 4 CPUs.

| Test | CPUs | Memory requested | Elapsed time | Max memory / RSS | CPU efficiency |
|---|---:|---:|---:|---:|---:|
| NA12878 | 8 | 16 GB | 00:07:18 | 15.32 GB | 33.30% |
| NA12891 | 8 | 16 GB | 00:08:01 | ~12.4 GB | Not recorded |
| NA12878 CPU test | 4 | 16 GB | 00:08:36 | 6.69 GB | 55.77% |

For NA12878, I increased the allocation from 4 to 8 CPUs reduced the runtime from 8:36 to 7:18, which was only about a 15% reduction in wall time while doubling the number of allocated CPUs. CPU efficiency also increased from 33.30% with 8 CPUs to 55.77% with 4 CPUs. Based on this comparison, I changed the final per-sample allocation to 4 CPUs.

I kept the per-sample memory request at 16 GB. One of the 8-CPU sample runs used 15.32 GB, so reducing the memory request based only on the lower memory observed in the single 4-CPU test could risk an out-of-memory failure. I also kept the wall-time request at 20 minutes. Successful sample runs completed in less than 10 minutes, while the deliberate 2-minute timeout test confirmed that an unrealistically short limit can terminate the pipeline before completion.

The final per-sample request is therefore 4 CPUs, 16 GB memory, and 20 minutes. This provides enough memory and wall-time margin while using fewer CPU resources than the initial 8-CPU request.
