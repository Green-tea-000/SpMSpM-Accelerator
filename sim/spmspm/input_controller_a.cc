#include "input_controller_a.h"

namespace spmspm {

    InputControllerA::InputControllerA(SpMSpMConfiguration &config, ClkCycle *c) : clk_cycle_(c) {
        n_rows_ = config.GetInt("n_rows");
        
        int dram_bus_width = config.GetInt("dram_bus_width");
        int row_pointer_width = config.GetInt("row_pointer_width");
        int col_index_width = config.GetInt("col_index_width");
        int value_width = config.GetInt("value_width");

        rpointer_bundle_size_ = dram_bus_width / row_pointer_width;
        // current implementation assumes that
        // row_pointer_width is a factor of dram_bus_width
        assert(rpointer_bundle_size_ * row_pointer_width == dram_bus_width);
        // rpointer_bundle_size_ should be >= 2
        assert(rpointer_bundle_size_ >= 2);

        cindex_value_bundle_size_ = dram_bus_width / (col_index_width + value_width);
        // current implementation assumes that
        // (col_index_width + value_width) is a factor of dram_bus_width
        assert(cindex_value_bundle_size_ * (col_index_width + value_width) == dram_bus_width);

        n_ways_merge_tree_ = config.GetInt("n_ways_merge_tree");

        // current implementation assumes that
        // either cindex_value_bundle_size_ is a factor of n_ways_merge_tree
        // or n_ways_merge_tree is a factor of cindex_value_bundle_size_
        if (cindex_value_bundle_size_ < n_ways_merge_tree_) {
            assert(n_ways_merge_tree_ % cindex_value_bundle_size_ == 0);
        } else {
            assert(cindex_value_bundle_size_ % n_ways_merge_tree_ == 0);
        }

        input_fifo_rpointer_ = nullptr;
        input_fifo_cindex_value_ = nullptr;

        output_flowctrl_rpointer_ = nullptr;
        output_flowctrl_cindex_value_ = nullptr;

        nnz_ = nullptr;
        nnz_valid_ = nullptr;

        output_fifos_rindex_.clear();
        output_fifos_cindex_value_.clear();

        rpointer_bundle_ = nullptr;
        cindex_value_bundle_ = nullptr;

        state_gen_rindex_ = kGenerateRowIndexIdle;
        currpointer_ = 0;
        gen_rindex_started_ = false;
        gen_rindex_currow_ = 0;
        gen_rindex_curptr_ = 0;

        if (cindex_value_bundle_size_ <= n_ways_merge_tree_) {
            state_mv_cindex_value_ = kMoveColIndexValueInProgress;
        } else {
            state_mv_cindex_value_ = kMoveColIndexValueIdle;
        }
        cindex_value_bundle_valid_ = false;
        mv_cindex_value_pointer_ = 0;
        mv_cindex_value_counter_ = 0;
    }

    void InputControllerA::AddInputFIFORowPointer(FIFO<DataBundle<int> *> *fifo) {
        input_fifo_rpointer_ = fifo;
    }

    void InputControllerA::AddInputFIFOColIndexValue(FIFO<DataBundle<IndexValue *> *> *fifo) {
        input_fifo_cindex_value_ = fifo;
    }

    void InputControllerA::AddOutputFlowCtrlRowPointer(bool *p) {
        output_flowctrl_rpointer_ = p;
    }

    void InputControllerA::AddOutputFlowCtrlColIndexValue(bool *p) {
        output_flowctrl_cindex_value_ = p;
    }

    void InputControllerA::AddOutputFIFORowIndex(FIFO<int> *fifo) {
        int n = (int) output_fifos_rindex_.size();
        assert(n < n_ways_merge_tree_);
        output_fifos_rindex_.push_back(fifo);
    }

    void InputControllerA::AddOutputFIFOColIndexValue(FIFO<IndexValue *> *fifo) {
        int n = (int) output_fifos_cindex_value_.size();
        assert(n < n_ways_merge_tree_);
        output_fifos_cindex_value_.push_back(fifo);
    }

    void InputControllerA::AddNnz(int *n, bool *v) {
        nnz_ = n;
        nnz_valid_ = v;
    }

    void InputControllerA::InitCheck() {
        assert(input_fifo_rpointer_ != nullptr);
        assert(input_fifo_cindex_value_ != nullptr);

        assert(output_flowctrl_rpointer_ != nullptr);
        assert(output_flowctrl_cindex_value_ != nullptr);

        assert(nnz_ != nullptr);
        assert(nnz_valid_ != nullptr);
        
        assert((int) output_fifos_rindex_.size() == n_ways_merge_tree_);
        assert((int) output_fifos_cindex_value_.size() == n_ways_merge_tree_);

        for (int i = 0; i < n_ways_merge_tree_; i++) {
            assert(output_fifos_rindex_[i] != nullptr);
            assert(output_fifos_cindex_value_[i] != nullptr);
        }
    }

    void InputControllerA::Evaluate() {
        int curr_cycle = clk_cycle_->GetCurrentCycle();

        ////// generate row indices
        
        switch (state_gen_rindex_) {
        case kGenerateRowIndexIdle:
        {
            if (!input_fifo_rpointer_->IsEmpty()) {
                // updated_state_[i].second.first = 0 => state_gen_rindex_
                updated_state_.push_back(
                    std::make_pair(curr_cycle, std::make_pair(0, kGenerateRowIndexInProgress)));
                // dequeue_[i].second = 0 => input_fifo_rpointer_
                dequeue_.push_back(std::make_pair(curr_cycle, 0));
                // updated_oflowctrl_[i].second.first = 0 => output_flowctrl_rpointer_
                updated_oflowctrl_.push_back(std::make_pair(curr_cycle, std::make_pair(0, true)));
            } else {
                updated_oflowctrl_.push_back(std::make_pair(curr_cycle, std::make_pair(0, false)));
            }
        }
        break;
        case kGenerateRowIndexInProgress:
        {
            updated_oflowctrl_.push_back(std::make_pair(curr_cycle, std::make_pair(0, false)));
            
            int rpointer_front = rpointer_bundle_->GetElement(0);
            
            if (currpointer_ == rpointer_front) {
                if (!gen_rindex_started_) {
                    // initialize gen_rindex_currow_
                    // updated_gen_rindex_regs_[i].second.first = 0 => gen_rindex_currow_
                    updated_gen_rindex_regs_.push_back(std::make_pair(curr_cycle, std::make_pair(0, 0)));

                    // set gen_rindex_started_ to "true"
                    updated_gen_rindex_started_.push_back(std::make_pair(curr_cycle, true));
                } else {
                    // increment gen_rindex_currow_
                    // updated_gen_rindex_regs_[i].second.first = 0 => gen_rindex_currow_
                    updated_gen_rindex_regs_.push_back(
                        std::make_pair(curr_cycle, std::make_pair(0, gen_rindex_currow_+1)));

                    // next state
                    if (gen_rindex_currow_ == n_rows_ - 1) { // finished processing last row
                        updated_state_.push_back(
                            std::make_pair(curr_cycle, std::make_pair(0, kGenerateRowIndexFinished)));
                    } else {
                        // finished processing current bundle
                        if (gen_rindex_currow_ % rpointer_bundle_size_ == rpointer_bundle_size_ - 2) {
                            updated_state_.push_back(
                                std::make_pair(curr_cycle, std::make_pair(0, kGenerateRowIndexIdle)));
                        }
                    }
                }
            } else {
                bool ofifos_ready = true;
                for (int i = 0; i < n_ways_merge_tree_; i++) {
                    if (output_fifos_rindex_[i]->IsFull()) {
                        ofifos_ready = false;
                        break;
                    }
                }

                if (ofifos_ready) {
                    int pointer_diff = rpointer_front - currpointer_;

                    // update gen_rindex_currow_ and state
                    if (pointer_diff <= n_ways_merge_tree_) {
                        // increment gen_rindex_currow_
                        // updated_gen_rindex_regs_[i].second.first = 0 => gen_rindex_currow_
                        updated_gen_rindex_regs_.push_back(
                            std::make_pair(curr_cycle, std::make_pair(0, gen_rindex_currow_+1)));
                        
                        // next state
                        if (gen_rindex_currow_ == n_rows_ - 1) { // finished processing last row
                            updated_state_.push_back(
                                std::make_pair(curr_cycle, std::make_pair(0, kGenerateRowIndexFinished)));
                        } else {
                            // finished processing current bundle
                            if (gen_rindex_currow_ % rpointer_bundle_size_ == rpointer_bundle_size_ - 2) {
                                updated_state_.push_back(
                                    std::make_pair(curr_cycle, std::make_pair(0, kGenerateRowIndexIdle)));
                            }
                        }
                    }

                    // new output data
                    int n_outputs = (pointer_diff < n_ways_merge_tree_)? pointer_diff : n_ways_merge_tree_;
                    for (int i = 0; i < n_ways_merge_tree_; i++) {
                        int offset = (i >= gen_rindex_curptr_)? (i - gen_rindex_curptr_) :
                            (i + n_ways_merge_tree_ - gen_rindex_curptr_);
                        if (offset < n_outputs) {
                            // e.g. n_ways_merge_tree_ = 8
                            //   new_odata_rindex_[i].second.first = 0...7 (output fifo id)
                            new_odata_rindex_.push_back(
                                std::make_pair(curr_cycle, std::make_pair(i, gen_rindex_currow_)));
                        }
                    }

                    // next currpointer_
                    updated_currpointer_.push_back(std::make_pair(curr_cycle, currpointer_ + n_outputs));

                    // next gen_rindex_curptr_
                    int next_gen_rindex_curptr = gen_rindex_curptr_ + n_outputs;
                    next_gen_rindex_curptr = (next_gen_rindex_curptr < n_ways_merge_tree_)?
                        next_gen_rindex_curptr : next_gen_rindex_curptr - n_ways_merge_tree_;
                    // updated_gen_rindex_regs_[i].second.first = 1 => gen_rindex_curptr_
                    updated_gen_rindex_regs_.push_back(
                        std::make_pair(curr_cycle, std::make_pair(1, next_gen_rindex_curptr)));
                }
            }
        }
        break;
        default: // kGenerateRowIndexFinished
        {
            updated_oflowctrl_.push_back(std::make_pair(curr_cycle, std::make_pair(0, false)));
            
            bool ofifos_ready = true;
            for (int i = 0; i < n_ways_merge_tree_; i++) {
                if (output_fifos_rindex_[i]->IsFull()) {
                    ofifos_ready = false;
                    break;
                }
            }

            if (ofifos_ready) {
                // send a tail (dummy) row index to each output fifo
                // (for detecting the end of the processing)
                for (int i = 0; i < n_ways_merge_tree_; i++) {
                    // e.g. n_ways_merge_tree_ = 8
                    //   new_odata_rindex_[i].second.first = 0...7 (output fifo id)
                    new_odata_rindex_.push_back(
                        std::make_pair(curr_cycle, std::make_pair(i, n_rows_)));
                }

                // change to initial state
                updated_state_.push_back(
                    std::make_pair(curr_cycle, std::make_pair(0, kGenerateRowIndexIdle)));
            }

            // reset registers
            updated_currpointer_.push_back(std::make_pair(curr_cycle, 0));
            updated_gen_rindex_started_.push_back(std::make_pair(curr_cycle, false));
            // updated_gen_rindex_regs_[i].second.first = 0 => gen_rindex_currow_
            // updated_gen_rindex_regs_[i].second.first = 1 => gen_rindex_curptr_
            updated_gen_rindex_regs_.push_back(
                std::make_pair(curr_cycle, std::make_pair(0, 0)));
            updated_gen_rindex_regs_.push_back(
                std::make_pair(curr_cycle, std::make_pair(1, 0)));
        }
        break;
        }

        
        ////// move column indices and values

        if (cindex_value_bundle_size_ <= n_ways_merge_tree_) {
            switch (state_mv_cindex_value_) {
            case kMoveColIndexValueInProgress:
            {
                bool ofifos_ready = true;
                for (int i = 0; i < cindex_value_bundle_size_; i++) {
                    if (output_fifos_cindex_value_[i+mv_cindex_value_pointer_]->IsFull()) {
                        ofifos_ready = false;
                        break;
                    }
                }
            
                if (!input_fifo_cindex_value_->IsEmpty() && ofifos_ready) {
                    // dequeue_[i].second = 1 => input_fifo_cindex_value_
                    dequeue_.push_back(std::make_pair(curr_cycle, 1));
                    updated_cindex_value_bundle_valid_.push_back(std::make_pair(curr_cycle, true));
                    // updated_oflowctrl_[i].second.first = 1 => output_flowctrl_cindex_value_
                    updated_oflowctrl_.push_back(std::make_pair(curr_cycle, std::make_pair(1, true)));

                    int next_mv_cindex_value_counter = mv_cindex_value_counter_ + cindex_value_bundle_size_;
                    // updated_mv_cindex_value_regs_[i].second.first = 0 => mv_cindex_value_counter_
                    updated_mv_cindex_value_regs_.push_back(
                        std::make_pair(curr_cycle, std::make_pair(0, next_mv_cindex_value_counter)));
                } else {
                    updated_oflowctrl_.push_back(std::make_pair(curr_cycle, std::make_pair(1, false)));
                }

                if (cindex_value_bundle_valid_ && ofifos_ready) {
                    if (input_fifo_cindex_value_->IsEmpty()) {
                        updated_cindex_value_bundle_valid_.push_back(std::make_pair(curr_cycle, false));
                    }

                    int delta;
                    if ((*nnz_valid_) && mv_cindex_value_counter_ >= (*nnz_)) { // last bundle
                        delta = cindex_value_bundle_size_ - (mv_cindex_value_counter_ - (*nnz_));
                        updated_state_.push_back(
                            std::make_pair(curr_cycle, std::make_pair(1, kMoveColIndexValueFinished)));
                    } else {
                        delta = cindex_value_bundle_size_;
                    }
                    
                    for (int i = 0; i < delta; i++) {
                        IndexValue *indval = cindex_value_bundle_->GetElement(i);
                        int j = i + mv_cindex_value_pointer_;
                        new_odata_cindex_value_.push_back(
                            std::make_pair(curr_cycle, std::make_pair(j, indval)));
                    }

                    int next_mv_cindex_value_pointer = mv_cindex_value_pointer_ + delta;
                    if (next_mv_cindex_value_pointer == n_ways_merge_tree_) {
                        next_mv_cindex_value_pointer = 0;
                    }
                    // updated_mv_cindex_value_regs_[i].second.first = 1 => mv_cindex_value_pointer_
                    updated_mv_cindex_value_regs_.push_back(
                        std::make_pair(curr_cycle, std::make_pair(1, next_mv_cindex_value_pointer)));
                }
            }
            break;
            default: // kMoveColIndexValueFinished
            {
                updated_oflowctrl_.push_back(std::make_pair(curr_cycle, std::make_pair(1, false)));
                
                bool ofifos_ready = true;
                for (int i = 0; i < n_ways_merge_tree_; i++) {
                    if (output_fifos_cindex_value_[i]->IsFull()) {
                        ofifos_ready = false;
                        break;
                    }
                }

                if (ofifos_ready) {
                    // send tail (dummy) index_value to each output fifo
                    // (for detecting the end of the processing)
                    for (int i = 0; i < n_ways_merge_tree_; i++) {
                        IndexValue *indval_tail = new(std::nothrow) IndexValue(0, 0, true);
                        new_odata_cindex_value_.push_back(
                            std::make_pair(curr_cycle, std::make_pair(i, indval_tail)));
                    }

                    // reset registers
                    reset_nnz_.push_back(curr_cycle);
                    updated_cindex_value_bundle_valid_.push_back(std::make_pair(curr_cycle, false));
                    // updated_mv_cindex_value_regs_[i].second.first = 0 => mv_cindex_value_counter_
                    // updated_mv_cindex_value_regs_[i].second.first = 1 => mv_cindex_value_pointer_
                    updated_mv_cindex_value_regs_.push_back(std::make_pair(curr_cycle, std::make_pair(0, 0)));
                    updated_mv_cindex_value_regs_.push_back(std::make_pair(curr_cycle, std::make_pair(1, 0)));

                    // change to initial state
                    updated_state_.push_back(
                        std::make_pair(curr_cycle, std::make_pair(1, kMoveColIndexValueInProgress)));
                }
            }
            break;
            }
        } else {
            switch (state_mv_cindex_value_) {
            case kMoveColIndexValueIdle:
            {
                if (!input_fifo_cindex_value_->IsEmpty()) {
                    // updated_state_[i].second.first = 1 => state_mv_cindex_value_
                    updated_state_.push_back(
                        std::make_pair(curr_cycle, std::make_pair(1, kMoveColIndexValueInProgress)));
                    // dequeue_[i].second = 1 => input_fifo_cindex_value_
                    dequeue_.push_back(std::make_pair(curr_cycle, 1));
                    // updated_oflowctrl_[i].second.first = 1 => output_flowctrl_cindex_value_
                    updated_oflowctrl_.push_back(std::make_pair(curr_cycle, std::make_pair(1, true)));
                } else {
                    updated_oflowctrl_.push_back(std::make_pair(curr_cycle, std::make_pair(1, false)));
                }
            }
            break;
            default: // kMoveColIndexValueInProgress
            {
                updated_oflowctrl_.push_back(std::make_pair(curr_cycle, std::make_pair(1, false)));

                bool ofifos_ready = true;
                for (int i = 0; i < n_ways_merge_tree_; i++) {
                    if (output_fifos_cindex_value_[i]->IsFull()) {
                        ofifos_ready = false;
                        break;
                    }
                }

                if (ofifos_ready) {
                    for (int i = 0; i < n_ways_merge_tree_; i++) {
                        int j = i + mv_cindex_value_pointer_;
                        IndexValue *indval = cindex_value_bundle_->GetElement(j);
                        new_odata_cindex_value_.push_back(
                            std::make_pair(curr_cycle, std::make_pair(i, indval)));
                    }

                    int next_mv_cindex_value_pointer = mv_cindex_value_pointer_ + n_ways_merge_tree_;
                    if (next_mv_cindex_value_pointer == cindex_value_bundle_size_) {
                        next_mv_cindex_value_pointer = 0;
                        // updated_state_[i].second.first = 1 => state_mv_cindex_value_
                        updated_state_.push_back(
                            std::make_pair(curr_cycle, std::make_pair(1, kMoveColIndexValueIdle)));
                    }
                    // updated_mv_cindex_value_regs_[i].second.first = 1 => mv_cindex_value_pointer_
                    updated_mv_cindex_value_regs_.push_back(
                        std::make_pair(curr_cycle, std::make_pair(1, next_mv_cindex_value_pointer)));
                }
            }
            break;
            }
        }
    }

    void InputControllerA::Update() {
        int curr_cycle = clk_cycle_->GetCurrentCycle();
        
        while (!dequeue_.empty()) {
            std::pair<ClkCycleType, int> const &item = dequeue_.front();

            int t = item.first;
            assert(t == curr_cycle);

            int fifo_id = item.second;
            if (fifo_id == 0) { // input_fifo_rpointer_
                rpointer_bundle_ = input_fifo_rpointer_->Pop();
            } else { // input_fifo_cindex_value_
                cindex_value_bundle_ = input_fifo_cindex_value_->Pop();
            }

            dequeue_.pop_front();
        }

        while (!updated_oflowctrl_.empty()) {
            std::pair<ClkCycleType, std::pair<int, bool>> const &item = updated_oflowctrl_.front();

            int t = item.first;
            assert(t == curr_cycle);

            int id = item.second.first;
            if (id == 0) { // output_flowctrl_rpointer_
                *output_flowctrl_rpointer_ = item.second.second;
            } else { // output_flowctrl_cindex_value_
                *output_flowctrl_cindex_value_ = item.second.second;
            }

            updated_oflowctrl_.pop_front();
        }

        while (!new_odata_rindex_.empty()) {
            std::pair<ClkCycleType, std::pair<int, int>> const &item = new_odata_rindex_.front();

            int t = item.first;
            assert(t == curr_cycle);

            int ofifo_id = item.second.first;

            output_fifos_rindex_[ofifo_id]->Push(item.second.second);

            new_odata_rindex_.pop_front();
        }

        while (!new_odata_cindex_value_.empty()) {
            std::pair<ClkCycleType, std::pair<int, IndexValue *>> const &item = new_odata_cindex_value_.front();

            int t = item.first;
            assert(t == curr_cycle);

            int ofifo_id = item.second.first;

            output_fifos_cindex_value_[ofifo_id]->Push(item.second.second);

            new_odata_cindex_value_.pop_front();
        }

        while (!updated_state_.empty()) {
            std::pair<ClkCycleType, std::pair<int, StateType>> const &item = updated_state_.front();

            int t = item.first;
            assert(t == curr_cycle);

            int id = item.second.first;
            if (id == 0) { // state_gen_rindex_
                state_gen_rindex_ = item.second.second;
            } else { // state_mv_cindex_value_
                state_mv_cindex_value_ = item.second.second;
            }

            updated_state_.pop_front();
        }

        while (!updated_currpointer_.empty()) {
            std::pair<ClkCycleType, int> const &item = updated_currpointer_.front();

            int t = item.first;
            assert(t == curr_cycle);

            currpointer_ = item.second;

            updated_currpointer_.pop_front();
        }

        while (!updated_gen_rindex_started_.empty()) {
            std::pair<ClkCycleType, bool> const &item = updated_gen_rindex_started_.front();

            int t = item.first;
            assert(t == curr_cycle);

            gen_rindex_started_ = item.second;

            updated_gen_rindex_started_.pop_front();
        }

        while (!updated_gen_rindex_regs_.empty()) {
            std::pair<ClkCycleType, std::pair<int, int>> const &item = updated_gen_rindex_regs_.front();

            int t = item.first;
            assert(t == curr_cycle);

            int id = item.second.first;
            if (id == 0) { // gen_rindex_currow_
                gen_rindex_currow_ = item.second.second;
                // shift element 1 => 0, 2 => 1, 3 => 2, and so on
                rpointer_bundle_->Shift();
            } else { // gen_rindex_curptr_
                gen_rindex_curptr_ = item.second.second;
            }

            updated_gen_rindex_regs_.pop_front();
        }

        while (!updated_cindex_value_bundle_valid_.empty()) {
            std::pair<ClkCycleType, bool> const &item = updated_cindex_value_bundle_valid_.front();

            int t = item.first;
            assert(t == curr_cycle);

            cindex_value_bundle_valid_ = item.second;

            updated_cindex_value_bundle_valid_.pop_front();
        }

        while (!updated_mv_cindex_value_regs_.empty()) {
            std::pair<ClkCycleType, std::pair<int, int>> const &item = updated_mv_cindex_value_regs_.front();

            int t = item.first;
            assert(t == curr_cycle);

            int id = item.second.first;
            if (id == 0) {
                mv_cindex_value_counter_ = item.second.second;
            } else {
                mv_cindex_value_pointer_ = item.second.second;
            }

            updated_mv_cindex_value_regs_.pop_front();
        }
    }

} // name space spmspm
