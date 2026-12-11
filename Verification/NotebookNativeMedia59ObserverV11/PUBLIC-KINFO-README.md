# Public terminal metadata repair

Run07 reached the original scalar ps boundary and exhausted its original3s full-snapshot budget. Replacing ps with full BSD arg=1 was attempted and correctly refused a foreign user's record: real02 FAILb660/closure63aa. That rejected alternative and its successful unit cases remain recorded separately.

This candidate uses ps's primary public sysctl(CTL_KERN,KERN_PROC,KERN_PROC_PID,pid) read directly. It is not a permission-denial fallback and does not elevate or change authority. Normal sysctl denial or an incomplete648-byte record refuses. The installed Xcode27.0/MacOSX27.0 arm64 SDK independently compiled exact sizeof/offsetof values (8fef/ba4c/physicald791). Runtime requires Darwin,arm64,little-endian,64-bit pointers. Only PID,PPID,PGID,state,birth seconds and microseconds are decoded. No pointers,credentials,argv,environment,private process memory or dummy vmspace/RSS are interpreted.

ExactPID,positivePPID/PGID,SZOMB5,validmicrosecondbirth and original>1s age margin are required. A second public PROC_PIDTASKINFO(arg0) must return exactly0/ESRCH. Live success—even zeroRSS—partial reads or EPERM refuse. Apple kern_exit detaches proc_task before publishingSZOMB; terminal rssBytes0 is an explicit dead-task proof, never a fabricated live measurement. Marker public-KERN_PROC_PID-SZOMB-and-TASKINFO-zero-ESRCH records that distinction.

The original verifier still reads two fresh terminal identities around SHORTBSDarg0 ESRCH and rejects protected/current/prospective owned PID,parent,group or live edges. All original global census/owned physical measurements and3s/8s/retry logic remain unchanged. Production warm/one-shot uses TracedPublicLibproc inheriting the new adapter; original PublicLibproc+ps parser remain for retained compatibility evidence. No native testcase/assertion/source/pin/product changed.

Primary Apple sources:
https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man3/sysctlbyname.3.html
https://github.com/apple-oss-distributions/adv_cmds/blob/main/ps/ps.c
https://github.com/apple-oss-distributions/xnu/blob/main/bsd/kern/kern_exit.c
https://github.com/apple-oss-distributions/xnu/blob/main/bsd/kern/proc_info.c

Eight focused candidate tests actually PASS0FAIL0SKIP. The46 original guard/diagnostic cases retain their previous valid execution because all those implementation bodies remain unchanged; they were not rerun or relabeled as a new combined54-test execution. The original wrong-module loaderERROR stays in the prior trial record. Real new adapter qualification and source review are still independent requirements; native59 remains NOT_RUN.
