// How much memory the app uses: Darwin's own names for it.
typealias integer_t = Int32
typealias natural_t = UInt32
typealias mach_msg_type_number_t = UInt32
typealias kern_return_t = Int32
typealias task_flavor_t = UInt32
typealias mach_port_t = UInt32
struct task_vm_info_data_t { var phys_footprint: UInt64 = 0, limit_bytes_remaining: UInt64 = 0; init() {} }
let KERN_SUCCESS: Int32 = 0, TASK_VM_INFO: Int32 = 22
nonisolated(unsafe) var mach_task_self_: mach_port_t = 0
func task_info(_ t: mach_port_t, _ f: task_flavor_t, _ i: UnsafeMutablePointer<integer_t>?, _ c: UnsafeMutablePointer<mach_msg_type_number_t>?) -> kern_return_t { 0 }
