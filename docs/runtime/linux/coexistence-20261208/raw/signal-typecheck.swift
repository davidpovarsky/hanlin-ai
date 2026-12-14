import Darwin
func observe(_ number: Int32) -> Int32 { var action = sigaction(); return sigaction(number, nil, &action) }
