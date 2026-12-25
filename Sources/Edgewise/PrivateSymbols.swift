import Foundation

/// Looks up a function in a system framework at run time.
/// Undocumented functions can disappear in a macOS update: callers get nil instead of a crash at launch.
func systemFunction<T>(_ name: String, in framework: String, as type: T.Type) -> T? {
    guard let handle = dlopen(framework, RTLD_NOW), let symbol = dlsym(handle, name) else { return nil }
    return unsafeBitCast(symbol, to: type)
}
