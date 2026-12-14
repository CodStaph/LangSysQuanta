fn read_cell(c: &Cell) -> Int {
    unsafe { *(c as *const Int) }
}
