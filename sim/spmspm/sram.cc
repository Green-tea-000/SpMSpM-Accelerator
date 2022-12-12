#include "sram.h"

namespace spmspm {
    
    template <class T>
    SRAM<T>::SRAM(int n) : size_(n) {
        assert(n > 0);
        mem_.resize(n);
    }

    template <class T>
    SRAM<T>::~SRAM() {
        mem_.clear();
    }

    template <class T>
    void SRAM<T>::Write(int addr, T data) {
        assert(addr < size_);
        mem_[addr] = data;
    }

    template <class T>
    T SRAM<T>::Read(int addr) {
        assert(addr < size_);
        return mem_[addr];
    }
    
} // name space spmspm

