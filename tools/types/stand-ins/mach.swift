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
// How many threads it has.
typealias thread_t = UInt32
typealias thread_act_t = UInt32
typealias thread_act_array_t = UnsafeMutablePointer<thread_act_t>
typealias vm_address_t = UInt
typealias vm_size_t = UInt
func task_threads(_ t: mach_port_t, _ l: UnsafeMutablePointer<thread_act_array_t?>?, _ c: UnsafeMutablePointer<mach_msg_type_number_t>?) -> kern_return_t { 0 }
@discardableResult func vm_deallocate(_ t: mach_port_t, _ a: vm_address_t, _ s: vm_size_t) -> kern_return_t { 0 }
func class_getInstanceMethod(_ one: AnyClass?, _ name: Selector) -> OpaquePointer? { no() }
func method_exchangeImplementations(_ a: OpaquePointer, _ b: OpaquePointer) {}
func class_getClassMethod(_ one: AnyClass?, _ name: Selector) -> OpaquePointer? { no() }
func class_getInstanceVariable(_ one: AnyClass?, _ name: String) -> OpaquePointer? { no() }
func class_getSuperclass(_ one: AnyClass?) -> AnyClass? { no() }
func class_copyIvarList(_ one: AnyClass?, _ count: UnsafeMutablePointer<UInt32>?) -> UnsafeMutablePointer<OpaquePointer>? { no() }
func ivar_getName(_ one: OpaquePointer) -> UnsafePointer<CChar>? { no() }
func object_getIvar(_ one: Any?, _ spot: OpaquePointer) -> Any? { no() }
func object_getClass(_ one: Any?) -> AnyClass? { no() }
func method_getImplementation(_ one: OpaquePointer) -> OpaquePointer { no() }
