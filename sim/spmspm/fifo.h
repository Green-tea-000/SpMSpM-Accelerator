#ifndef __FIFO__
#define __FIFO__

#include <deque>
#include <cassert>

namespace spmspm {

    template <class T>
    class FIFO {
    private:
        std::deque<T> buffer_;
        int size_;

    public:
        FIFO(int len) : size_(len) {
            assert(len > 0);
        }
        
        ~FIFO() {};
        
        int GetOccupancy() {
            return (int)buffer_.size();
        }
        
        bool IsEmpty() {
            int curr_occupancy;
            curr_occupancy = GetOccupancy();
            return (curr_occupancy == 0);
        }
        
        bool IsFull() {
            int curr_occupancy;
            curr_occupancy = GetOccupancy();
            return (curr_occupancy == size_);
        }
        
        void Push(T e) {
            assert(!IsFull());
            buffer_.push_back(e);
        }
        
        T Pop() {
            assert(!IsEmpty());
            T e;
            e = buffer_.front();
            buffer_.pop_front();
            return e;
        }
        
        T Peek() {
            assert(!IsEmpty());
            T e;
            e = buffer_.front();
            return e;
        }
        
        void PeekMultipleElements(int n_elements, T a[]) {
            int curr_occupancy;
            curr_occupancy = GetOccupancy();
            assert(curr_occupancy >= n_elements);
            auto iter = buffer_.begin();
            for (int i = 0; i < n_elements; i++) {
                a[i] = *iter;
                iter++;
            }
        }
    };

} // name space spmspm

#endif // !__FIFO__
