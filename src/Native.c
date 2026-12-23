#include "Native.h"
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <libproc.h>
#include <sys/sysctl.h>
#include <sys/resource.h>
#include <string.h>
#include <stdlib.h>

static int usage(int pid, struct rusage_info_v2 *r) {
    return proc_pid_rusage(pid, RUSAGE_INFO_V2, (rusage_info_t *)r) == 0;
}
int collect(Reading *rows, int cap) {
    int *pids = malloc(cap * sizeof(int));
    if (!pids) return -1;
    int n=proc_listallpids(pids,cap*sizeof(int)), count=0;
    if (n>=cap || n<=0) {free(pids); return n>=cap ? -2 : -1;}
    for(int i=0;i<n;i++) {
        struct rusage_info_v2 r;
        if(pids[i]>0 && usage(pids[i],&r))
            rows[count++]=(Reading){pids[i],r.ri_proc_start_abstime,r.ri_user_time+r.ri_system_time,r.ri_phys_footprint};
    }
    free(pids);
    return count;
}
int identify(int pid, uint64_t birth, char *name, int len, char *path, int size) {
    struct proc_bsdinfo b={0};
    int ok=proc_pidinfo(pid,PROC_PIDTBSDINFO,0,&b,sizeof b);
    if(ok==sizeof b) strlcpy(name,b.pbi_name[0]?b.pbi_name:b.pbi_comm,len);
    else proc_name(pid,name,len);
    proc_pidpath(pid,path,size);
    struct rusage_info_v2 r;
    if(!usage(pid,&r) || birth!=r.ri_proc_start_abstime) {name[0]=path[0]=0; return -1;}
    return (int)b.pbi_ppid;
}
Machine state(void) {
    Machine m={.ticks=mach_absolute_time()};
    host_t h=mach_host_self();
    host_cpu_load_info_data_t c;
    mach_msg_type_number_t n=HOST_CPU_LOAD_INFO_COUNT;
    if(host_statistics(h,HOST_CPU_LOAD_INFO,(host_info_t)&c,&n)==KERN_SUCCESS) {
        m.busy=c.cpu_ticks[CPU_STATE_USER]+c.cpu_ticks[CPU_STATE_SYSTEM]+c.cpu_ticks[CPU_STATE_NICE];
        m.idle=c.cpu_ticks[CPU_STATE_IDLE]; m.valid=1;
    }
    vm_statistics64_data_t v;
    n=HOST_VM_INFO64_COUNT;
    if(host_statistics64(h,HOST_VM_INFO64,(host_info64_t)&v,&n)==KERN_SUCCESS) {
        int64_t pages=(int64_t)v.internal_page_count+v.wire_count+v.compressor_page_count-v.purgeable_count;
        if(pages>0) m.used=pages*vm_kernel_page_size;
    }
    mach_port_deallocate(mach_task_self(),h);
    size_t len=sizeof(m.pressure);
    if(sysctlbyname("kern.memorystatus_vm_pressure_level",&m.pressure,&len,NULL,0)) m.pressure=0;
    struct xsw_usage swap;
    len=sizeof swap;
    if(!sysctlbyname("vm.swapusage",&swap,&len,NULL,0)) m.swap=swap.xsu_used;
    return m;
}
