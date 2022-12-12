#ifndef __CLK_CYCLE__
#define __CLK_CYCLE__

#include <cassert>

namespace spmspm {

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

} // name space spmspm

#endif // !__CLK_CYCLE__
