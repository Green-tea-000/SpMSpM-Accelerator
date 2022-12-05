#ifndef __CLK_CYCLE__
#define __CLK_CYCLE__

#include <cassert>

namespace spmm {

    typedef long long ClkCycleType;

    class ClkCycle {
    private:
        ClkCycleType cycle_;

    public:
        ClkCycle();
        ~ClkCycle() {};

        void Tick();
        ClkCycleType GetCurrentCycle();
        void Reset();
    };

} // name space spmm

#endif // !__CLK_CYCLE__
