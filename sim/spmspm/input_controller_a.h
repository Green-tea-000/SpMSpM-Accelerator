#ifndef __INPUT_CONTROLLER_A__
#define __INPUT_CONTROLLER_A__

#include <vector>
#include <deque>
#include <cassert>
#include "spmspm_config.h"
#include "clk_cycle.h"
#include "data_type.h"
#include "fifo.h"

namespace spmspm {

    class InputControllerA {
    private:
        // number of rows
        int n_rows_;
        
        // number of row poiters contained in each data block loaded from DRAM
        // = dram_bus_width / row_pointer_width
        int rpointer_bundle_size_;

        // number of (column index, value) pairs contained in each data block loaded from DRAM
        // = dram_bus_width / (col_index_width + value_width)
        int cindex_value_bundle_size_;

        // number of input sequences to merge tree
        int n_ways_merge_tree_;
        
        // fifo buffers storing matrix A data loaded from DRAM
        FIFO<DataBundle<int> *> *input_fifo_rpointer_; // row pointers
        FIFO<DataBundle<IndexValue *> *> *input_fifo_cindex_value_; // (column index, value) pairs

        // output flow control for input fifos
        bool *output_flowctrl_rpointer_;
        bool *output_flowctrl_cindex_value_;

        // total number of nonzeros
        int *nnz_;
        bool *nnz_valid_;

        // fifo buffers connected to next processing stage
        std::vector<FIFO<int> *> output_fifos_rindex_;
        std::vector<FIFO<IndexValue *> *> output_fifos_cindex_value_;

        DataBundle<int> *rpointer_bundle_;
        DataBundle<IndexValue *> *cindex_value_bundle_;

        enum StateType {
            kGenerateRowIndexIdle,
            kGenerateRowIndexInProgress,
            kGenerateRowIndexFinished,
            kMoveColIndexValueIdle,
            kMoveColIndexValueInProgress,
            kMoveColIndexValueFinished
        };
        StateType state_gen_rindex_;
        StateType state_mv_cindex_value_;

        int currpointer_;
        bool gen_rindex_started_;
        
        int gen_rindex_currow_;
        int gen_rindex_curptr_;

        bool cindex_value_bundle_valid_;
        int mv_cindex_value_pointer_;
        int mv_cindex_value_counter_;

        // dequeue_[i].second = 0 => input_fifo_rpointer_
        // dequeue_[i].second = 1 => input_fifo_cindex_value_
        std::deque<std::pair<ClkCycleType, int>> dequeue_;

        // updated_oflowctrl_[i].second.first = 0 => output_flowctrl_rpointer_
        // updated_oflowctrl_[i].second.first = 1 => output_flowctrl_cindex_value_
        std::deque<std::pair<ClkCycleType, std::pair<int, bool>>> updated_oflowctrl_;

        std::deque<ClkCycleType> reset_nnz_;

        // e.g. n_ways_merge_tree_ = 8
        //   new_odata_rindex_[i].second.first = 0...7 (output fifo id)
        //   new_odata_cindex_value_[i].second.first = 0...7 (output fifo id)
        std::deque<std::pair<ClkCycleType, std::pair<int, int>>> new_odata_rindex_;
        std::deque<std::pair<ClkCycleType, std::pair<int, IndexValue *>>> new_odata_cindex_value_;

        // updated_state_[i].second.first = 0 => state_gen_rindex_
        // updated_state_[i].second.first = 1 => state_mv_cindex_value_
        std::deque<std::pair<ClkCycleType, std::pair<int, StateType>>> updated_state_;

        std::deque<std::pair<ClkCycleType, int>> updated_currpointer_;
        std::deque<std::pair<ClkCycleType, bool>> updated_gen_rindex_started_;

        // updated_gen_rindex_regs_[i].second.first = 0 => gen_rindex_currow_
        // updated_gen_rindex_regs_[i].second.first = 1 => gen_rindex_curptr_
        std::deque<std::pair<ClkCycleType, std::pair<int, int>>> updated_gen_rindex_regs_;

        std::deque<std::pair<ClkCycleType, bool>> updated_cindex_value_bundle_valid_;
        // std::deque<std::pair<ClkCycleType, int>> updated_mv_cindex_value_pointer_;
        // std::deque<std::pair<ClkCycleType, int>> updated_mv_cindex_value_counter_;
        // updated_mv_cindex_value_regs_[i].second.first = 0 => mv_cindex_value_counter_
        // updated_mv_cindex_value_regs_[i].second.first = 1 => mv_cindex_value_pointer_
        std::deque<std::pair<ClkCycleType, std::pair<int, int>>> updated_mv_cindex_value_regs_;
        
        ClkCycle *clk_cycle_;

    public:
        InputControllerA(SpMSpMConfiguration &config, ClkCycle *c);

        void AddInputFIFORowPointer(FIFO<DataBundle<int> *> *fifo);
        void AddInputFIFOColIndexValue(FIFO<DataBundle<IndexValue *> *> *fifo);

        void AddOutputFlowCtrlRowPointer(bool *p);
        void AddOutputFlowCtrlColIndexValue(bool *p);

        void AddNnz(int *n, bool *v);

        void AddOutputFIFORowIndex(FIFO<int> *fifo);
        void AddOutputFIFOColIndexValue(FIFO<IndexValue *> *fifo);

        void InitCheck();

        void Evaluate();
        void Update();
    };

} // name space spmspm

#endif // !__INPUT_CONTROLLER_A__
