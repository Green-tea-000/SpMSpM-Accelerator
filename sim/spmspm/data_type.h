#ifndef __DATA_TYPE__
#define __DATA_TYPE__

#include <vector>
#include <cassert>

namespace spmspm {

    typedef int MatrixDataType;

    class COOTuple {
    private:
        int row_index_;
        int col_index_;
        MatrixDataType value_;

        bool valid_;
        bool tail_;

    public:
        COOTuple(int rindex, int cindex, MatrixDataType value, bool valid, bool tail);
        ~COOTuple() {};

        int GetRowIndex();
        int GetColIndex();
        MatrixDataType GetValue();
        bool IsValid();
        bool IsTail();
    };

    class IndexValue {
    private:
        int index_;
        MatrixDataType value_;
        bool tail_;

    public:
        IndexValue(int index, MatrixDataType value, bool tail);
        ~IndexValue() {};

        int GetIndex();
        MatrixDataType GetValue();
        bool IsTail();
    };

    template <class T>
    class DataBundle {
    private:
        std::vector<T> data_;
        int n_elements_;

    public:
        DataBundle(int n) : n_elements_(n) {
            assert(n > 0);
        }
        
        ~DataBundle() {};
        
        int GetOccupancy() {
            return (int)data_.size();
        }
        
        void AddElement(T e) {
            int curr_occupancy;
            curr_occupancy = GetOccupancy();
            assert(curr_occupancy < n_elements_);
            data_.push_back(e);
        }
        
        T GetElement(int i) {
            int curr_occupancy;
            curr_occupancy = GetOccupancy();
            assert(curr_occupancy == n_elements_);
            assert(i < n_elements_);

            return data_[i];
        }
        
        void Shift() {
            int curr_occupancy;
            curr_occupancy = GetOccupancy();
            assert(curr_occupancy == n_elements_);

            for (int i = 0; i < n_elements_ - 1; i++) {
                data_[i] = data_[i+1];
            }
        }
    };

} // name space spmspm

#endif // !__DATA_TYPE__
