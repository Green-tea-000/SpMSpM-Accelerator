#include "merge_node.h"

namespace spmspm {

    MergeNode::MergeNode(SpMSpMConfiguration &config, int tpc, ClkCycle *c) :
        n_tuples_per_cycle_(tpc),
        clk_cycle_(c) {
        credit_in_ = nullptr;
        credit_out_a_ = nullptr;
        credit_out_b_ = nullptr;
        int merge_fifo_size = config.GetInt("merge_fifo_size");
        credit_counter_ = tpc * merge_fifo_size * 2;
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
        finish_flag_ = false;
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

    void MergeNode::AddCreditIn(int *c) {
        credit_in_ = c;
        *credit_in_ = 0;
    }

    void MergeNode::AddCreditOutA(int *c) {
        credit_out_a_ = c;
        *credit_out_a_ = 0;
    }

    void MergeNode::AddCreditOutB(int *c) {
        credit_out_b_ = c;
        *credit_out_b_ = 0;
    }

    void MergeNode::ConstructMergeNode() {
        int n_ififos_a, n_ififos_b, n_ofifos;

        n_ififos_a = input_fifos_a_.size();
        n_ififos_b = input_fifos_b_.size();
        n_ofifos = output_fifos_.size();

        assert(n_ififos_a == n_tuples_per_cycle_);
        assert(n_ififos_b == n_tuples_per_cycle_);
        assert(n_ofifos == n_tuples_per_cycle_ * 2);

        assert(credit_in_ != nullptr);
        assert(credit_out_a_ != nullptr);
        assert(credit_out_b_ != nullptr);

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

        int next_credit_out_a = 0, next_credit_out_b = 0;

        for (int i = 0; i < n_tuples_per_cycle_; i++) {
            if (finish_flag_) {
                // reset regs_a_[i] and regs_b_[i] with bubbles
                COOTuple *tuple_a = new(std::nothrow) COOTuple(0, 0, 0, false, false); // bubble
                COOTuple *tuple_b = new(std::nothrow) COOTuple(0, 0, 0, false, false); // bubble
                updated_regs_.push_back(std::make_pair(curr_cycle, std::make_pair(i, tuple_a)));
                updated_regs_.push_back(std::make_pair(curr_cycle,
                                                       std::make_pair(n_tuples_per_cycle_+i, tuple_b)));
                
                // clean up the i-th fifo in input_fifos_a_
                if (!input_fifos_a_[i]->IsEmpty()) {
                    dequeue_.push_back(std::make_pair(curr_cycle, i));
                    next_credit_out_a++;
                }
                
                // clean up the (n_tuples_per_cycle_-1-i)-th fifo in input_fifos_b_
                if (!input_fifos_b_[n_tuples_per_cycle_-1-i]->IsEmpty()) {
                    dequeue_.push_back(std::make_pair(curr_cycle, 2*n_tuples_per_cycle_-1-i));
                    next_credit_out_b++;
                }
            } else {
                if (sel[i] == 0) {
                    if ((!invalid_tuples_exist && credit_counter_ >= n_tuples_per_cycle_ * 2) ||
                        (!regs_a_[i]->IsValid())) {
                        COOTuple *tuple_a;
                        if (input_fifos_a_[i]->IsEmpty()) {
                            tuple_a = new(std::nothrow) COOTuple(0, 0, 0, false, false); // bubble
                        } else {
                            tuple_a = input_fifos_a_[i]->Peek();
                            // dequeue the i-th fifo in input_fifos_a_
                            dequeue_.push_back(std::make_pair(curr_cycle, i));
                            next_credit_out_a++;
                        }
                        // update the i-th register in regs_a_
                        updated_regs_.push_back(std::make_pair(curr_cycle, std::make_pair(i, tuple_a)));
                    }
                } else {
                    if ((!invalid_tuples_exist && credit_counter_ >= n_tuples_per_cycle_ * 2) ||
                        (!regs_b_[i]->IsValid())) {
                        COOTuple *tuple_b;
                        if (input_fifos_b_[n_tuples_per_cycle_-1-i]->IsEmpty()) {
                            tuple_b = new(std::nothrow) COOTuple(0, 0, 0, false, false); // bubble
                        } else {
                            tuple_b = input_fifos_b_[n_tuples_per_cycle_-1-i]->Peek();
                            // dequeue the (n_tuples_per_cycle_-1-i)-th fifo in input_fifos_b_
                            dequeue_.push_back(std::make_pair(curr_cycle, 2*n_tuples_per_cycle_-1-i));
                            next_credit_out_b++;
                        }
                        // update the i-th register in regs_b_
                        updated_regs_.push_back(std::make_pair(curr_cycle,
                                                               std::make_pair(n_tuples_per_cycle_+i, tuple_b)));
                    }
                }
            }

            // regs_min_
            COOTuple *tuple_min;
            if (finish_flag_ && finish_counter_ < 2 && credit_counter_ >= n_tuples_per_cycle_ * 2) {
                tuple_min = new(std::nothrow) COOTuple(0, 0, 0, true, true); // tail-padding
            } else if (!invalid_tuples_exist && !tail_tuples_exist &&
                       credit_counter_ >= n_tuples_per_cycle_ * 2) {
                tuple_min = (sel[i] == 0)? regs_a_[i] : regs_b_[i];
            } else {
                tuple_min = new(std::nothrow) COOTuple(0, 0, 0, false, false); // bubble
            }
            updated_regs_.push_back(std::make_pair(curr_cycle,
                                                   std::make_pair(2*n_tuples_per_cycle_+i, tuple_min)));
        }

        // finish_flag_
        if (!finish_flag_ && tail_tuples_exist) {
            updated_finish_flag_.push_back(std::make_pair(curr_cycle, true));
        } else if (finish_counter_ == 2) {
            updated_finish_flag_.push_back(std::make_pair(curr_cycle, false));
        }

        // finish_counter_
        if (finish_flag_ && finish_counter_ < 2 && credit_counter_ >= n_tuples_per_cycle_ * 2) {
            updated_finish_counter_.push_back(std::make_pair(curr_cycle, finish_counter_ + 1));
        } else if (finish_counter_ == 2) {
            updated_finish_counter_.push_back(std::make_pair(curr_cycle, 0));
        }

        // credit_out_a_, credit_out_b_
        updated_credit_out_a_.push_back(std::make_pair(curr_cycle, next_credit_out_a));
        updated_credit_out_b_.push_back(std::make_pair(curr_cycle, next_credit_out_b));

        // credit_counter_
        int next_credit_counter = credit_counter_ + (*credit_in_);
        if ((finish_flag_ && finish_counter_ < 2 && credit_counter_ >= n_tuples_per_cycle_ * 2) ||
            (!invalid_tuples_exist && !tail_tuples_exist && credit_counter_ >= n_tuples_per_cycle_ * 2)) {
            next_credit_counter -= n_tuples_per_cycle_;
        }
        updated_credit_counter_.push_back(std::make_pair(curr_cycle, next_credit_counter));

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

        while (!updated_credit_out_a_.empty()) {
            std::pair<ClkCycleType, int> const &item = updated_credit_out_a_.front();

            int t = item.first;
            assert(t == curr_cycle);

            *credit_out_a_ = item.second;
            updated_credit_out_a_.pop_front();
        }

        while (!updated_credit_out_b_.empty()) {
            std::pair<ClkCycleType, int> const &item = updated_credit_out_b_.front();

            int t = item.first;
            assert(t == curr_cycle);

            *credit_out_b_ = item.second;
            updated_credit_out_b_.pop_front();
        }

        while (!updated_credit_counter_.empty()) {
            std::pair<ClkCycleType, int> const &item = updated_credit_counter_.front();

            int t = item.first;
            assert(t == curr_cycle);

            credit_counter_ = item.second;
            updated_credit_counter_.pop_front();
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

        while (!updated_finish_flag_.empty()) {
            std::pair<ClkCycleType, bool> const &item = updated_finish_flag_.front();

            int t = item.first;
            assert(t == curr_cycle);

            finish_flag_ = item.second;
            updated_finish_flag_.pop_front();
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

} // name space spmspm

