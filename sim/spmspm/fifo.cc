#include "fifo.h"

namespace spmspm {

    template <class T>
    FIFO<T>::FIFO(int len) : size_(len) {
        assert(len > 0);
    }

    template <class T>
    bool FIFO<T>::IsEmpty() {
        int curr_occupancy;
        curr_occupancy = GetOccupancy();
        return (curr_occupancy == 0);
    }

    template <class T>
    bool FIFO<T>::IsFull() {
        int curr_occupancy;
        curr_occupancy = GetOccupancy();
        return (curr_occupancy == size_);
    }

    template <class T>
    int FIFO<T>::GetOccupancy() {
        return (int)buffer_.size();
    }

    template <class T>
    void FIFO<T>::Push(T e) {
        assert(!IsFull());
        buffer_.push_back(e);
    }

    template <class T>
    T FIFO<T>::Pop() {
        assert(!IsEmpty());
        T e;
        e = buffer_.front();
        buffer_.pop_front();
        return e;
    }

    template <class T>
    T FIFO<T>::Peek() {
        assert(!IsEmpty());
        T e;
        e = buffer_.front();
        return e;
    }

    template <class T>
    void FIFO<T>::PeekMultipleElements(int n_elements, T a[]) {
        int curr_occupancy;
        curr_occupancy = GetOccupancy();
        assert(curr_occupancy >= n_elements);
        auto iter = buffer_.begin();
        for (int i = 0; i < n_elements; i++) {
            a[i] = *iter;
            iter++;
        }
    }

} // name space spmspm
