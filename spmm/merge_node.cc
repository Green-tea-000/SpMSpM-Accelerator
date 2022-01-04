#include "merge_node.h"

namespace spmm {

    MergeNode::MergeNode(int tpc, ClkCycle *c) :
        n_tuples_per_cycle_(tpc),
        clk_cycle_(c) {
        for (int i = 0; i < tpc; i++) {
            COOTuple *ra = new(std::nothrow) COOTuple(0, 0, 0, false, false);
            COOTuple *rb = new(std::nothrow) COOTuple(0, 0, 0, false, false);
            COOTuple *rmin = new(std::nothrow) COOTuple(0, 0, 0, false, false);
            assert(ra != nullptr);
            assert(rb != nullptr);
            assert(rmin != nullptr);
            regs_a_.push_back(ra);
            regs_b_.push_back(rb);
            regs_min_.push_back(rmin);
        }
        merge_network_ = new(std::nothrow) MergeNetwork(tpc, c);
        assert(merge_network_ != nullptr);
        finish_counter_ = 0;
    }
    
    MergeNode::~MergeNode() {
        for (int i = 0; i < n_tuples_per_cycle_; i++) {
            delete regs_a_[i];
            delete regs_b_[i];
            delete regs_min_[i];
        }
        delete merge_network_;
    }

    void MergeNode::AddFIFO(MergeFIFO *fifo, MergeNodeFIFOType ftype) {
        int n;
        
        switch (ftype) {
        case kMergeNodeFIFOInA:
            n = input_fifos_a_.size();
            assert(n < n_tuples_per_cycle_);
            input_fifos_a_.push_back(fifo);
            break;
        case kMergeNodeFIFOInB:
            n = input_fifos_b_.size();
            assert(n < n_tuples_per_cycle_);
            input_fifos_b_.push_back(fifo);
            break;
        default: // kMergeNodeFIFOOut
            n = output_fifos_.size();
            assert(n < n_tuples_per_cycle_ * 2);
            output_fifos_.push_back(fifo);
            break;
        }
    }

    void MergeNode::ConstructMergeNode() {
        int n_ififos_a, n_ififos_b, n_ofifos;

        n_ififos_a = input_fifos_a_.size();
        n_ififos_b = input_fifos_b_.size();
        n_ofifos = output_fifos_.size();

        assert(n_ififos_a == n_tuples_per_cycle_);
        assert(n_ififos_b == n_tuples_per_cycle_);
        assert(n_ofifos == n_tuples_per_cycle_ * 2);

        for (int i = 0; i < n_tuples_per_cycle_; i++) {
            merge_network_->AddInputReg(&regs_min_[i]);
        }
        for (int i = 0; i < n_tuples_per_cycle_ * 2; i++) {
            merge_network_->AddOutputFIFO(output_fifos_[i]);
        }
        merge_network_->ConstructMergeNetwork();
    }

    void MergeNode::Evaluate() {
        int curr_cycle = clk_cycle_->GetCurrentCycle();

        bool invalid_tuples_exist = false;
        for (int i = 0; i < n_tuples_per_cycle_; i++) {
            if (!regs_a_[i]->IsValid() || !regs_b_[i]->IsValid()) {
                invalid_tuples_exist = true;
                break;
            }
        }

        bool tail_tuples_exist = false;
        for (int i = 0; i < n_tuples_per_cycle_; i++) {
            if (regs_min_[i]->IsTail()) {
                tail_tuples_exist = true;
                break;
            }
        }
        
        int sel[n_tuples_per_cycle_];
        for (int i = 0; i < n_tuples_per_cycle_; i++) {
            int row_index_a = regs_a_[i]->GetRowIndex();
            int row_index_b = regs_b_[i]->GetRowIndex();
            int col_index_a = regs_a_[i]->GetColIndex();
            int col_index_b = regs_b_[i]->GetColIndex();
            bool is_valid_a = regs_a_[i]->IsValid();
            bool is_valid_b = regs_b_[i]->IsValid();
            bool is_tail_a = regs_a_[i]->IsTail();
            bool is_tail_b = regs_b_[i]->IsTail();

            if (is_tail_a && is_tail_b) {
                sel[i] = 0;
            } else if (is_tail_a) {
                sel[i] = 1;
            } else if (is_tail_b) {
                sel[i] = 0;
            } else {
                if (is_valid_a && is_valid_b) {
                    sel[i] = ((row_index_a < row_index_b) ||
                              (row_index_a == row_index_b && col_index_a <= col_index_b))? 0 : 1;
                } else if (is_valid_a) {
                    sel[i] = 1;
                } else if (is_valid_b) {
                    sel[i] = 0;
                } else {
                    sel[i] = 0;
                }
            }
        }

        for (int i = 0; i < n_tuples_per_cycle_; i++) {
            if (sel[i] == 0) {
                if (!invalid_tuples_exist || !regs_a_[i]->IsValid()) {
                    COOTuple *tuple_a;
                    if (input_fifos_a_[i]->IsEmpty()) {
                        tuple_a = new(std::nothrow) COOTuple(0, 0, 0, false, false); // bubble
                    } else {
                        tuple_a = input_fifos_a_[i]->Peek();
                        // dequeue the i-th fifo in input_fifos_a_
                        dequeue_.push_back(std::make_pair(curr_cycle, i));
                    }
                    // update the i-th register in regs_a_
                    updated_regs_.push_back(std::make_pair(curr_cycle, std::make_pair(i, tuple_a)));
                }
            } else {
                if (!invalid_tuples_exist || !regs_b_[i]->IsValid()) {
                    COOTuple *tuple_b;
                    if (input_fifos_b_[n_tuples_per_cycle_-1-i]->IsEmpty()) {
                        tuple_b = new(std::nothrow) COOTuple(0, 0, 0, false, false); // bubble
                    } else {
                        tuple_b = input_fifos_b_[n_tuples_per_cycle_-1-i]->Peek();
                        // dequeue the (n_tuples_per_cycle_-1-i)-th fifo in input_fifos_b_
                        dequeue_.push_back(std::make_pair(curr_cycle, 2*n_tuples_per_cycle_-1-i));
                    }
                    // update the i-th register in regs_b_
                    updated_regs_.push_back(std::make_pair(curr_cycle,
                                                           std::make_pair(n_tuples_per_cycle_+i, tuple_b)));
                }
            }

            // regs_min_
            COOTuple *tuple_min;
            if (tail_tuples_exist && finish_counter_ < 2) {
                tuple_min = new(std::nothrow) COOTuple(0, 0, 0, true, true); // tail-padding
            } else if (invalid_tuples_exist) {
                tuple_min = new(std::nothrow) COOTuple(0, 0, 0, false, false); // bubble
            } else {
                tuple_min = (sel[i] == 0)? regs_a_[i] : regs_b_[i];
            }
            updated_regs_.push_back(std::make_pair(curr_cycle,
                                                   std::make_pair(2*n_tuples_per_cycle_+i, tuple_min)));
        }

        // finish_counter_
        if (tail_tuples_exist) {
            int next_finish_counter = (finish_counter_ == 2)? 0 : finish_counter_ + 1;
            updated_finish_counter_.push_back(std::make_pair(curr_cycle, next_finish_counter));
        }

        merge_network_->Evaluate();
    }

    void MergeNode::Update() {
        int curr_cycle = clk_cycle_->GetCurrentCycle();

        while (!dequeue_.empty()) {
            std::pair<ClkCycleType, int> const &item = dequeue_.front();

            int t = item.first;
            assert(t == curr_cycle);

            int fifo_id = item.second;
            if (fifo_id < n_tuples_per_cycle_) { // a fifo in set A
                input_fifos_a_[fifo_id]->Pop();
            } else { // a fifo in set B
                input_fifos_b_[fifo_id-n_tuples_per_cycle_]->Pop();
            }

            dequeue_.pop_front();
        }

        while (!updated_regs_.empty()) {
            std::pair<ClkCycleType, std::pair<int, COOTuple*>> const &item = updated_regs_.front();

            int t = item.first;
            assert(t == curr_cycle);

            int reg_id = item.second.first;
            COOTuple *reg = item.second.second;
            if (reg_id < n_tuples_per_cycle_) { // regs_a_
                regs_a_[reg_id] = reg;
            } else if (reg_id < (2 * n_tuples_per_cycle_)) { // regs_b_
                reg_id -= n_tuples_per_cycle_;
                regs_b_[reg_id] = reg;
            } else { // regs_min_
                reg_id -= (2 * n_tuples_per_cycle_);
                regs_min_[reg_id] = reg;
            }

            updated_regs_.pop_front();
        }

        while (!updated_finish_counter_.empty()) {
            std::pair<ClkCycleType, int> const &item = updated_finish_counter_.front();

            int t = item.first;
            assert(t == curr_cycle);

            finish_counter_ = item.second;
            updated_finish_counter_.pop_front();
        }

        merge_network_->Update();
    }

} // name space spmm

