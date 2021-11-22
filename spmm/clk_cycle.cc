#include "clk_cycle.h"

namespace spmm {

    ClkCycle::ClkCycle() {
        cycle_ = 0;
    }

    void ClkCycle::Tick() {
        cycle_++;
    }

    ClkCycleType ClkCycle::GetCurrentCycle() {
        return cycle_;
    }

    void ClkCycle::Reset() {
        cycle_ = 0;
    }

} // name space spmm

