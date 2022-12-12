#ifndef __SRAM__
#define __SRAM__

#include <cassert>
#include <vector>

namespace spmspm {
    template <class T>
    class SRAM {
    private:
        std::vector<T> mem_;
        int size_;

    public:
        SRAM(int n);
        ~SRAM();
        void Write(int addr, T data);
        T Read(int addr);
    };
} // name space spmspm

#endif // !__SRAM__
