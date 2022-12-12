#include "merge_network.h"


namespace spmspm {

    MergeNetwork::MergeNetwork(int tpc, ClkCycle *c) :
        n_tuples_per_cycle_(tpc),
        clk_cycle_(c) {
        n_stages_ = (int) std::log2((float)tpc);
        // current implementation: tpc must be a power of 2
        assert(tpc == (1 << n_stages_));
        n_pipeline_regs_ = n_stages_ * tpc;
        for (int i = 0; i < n_pipeline_regs_; i++) {
            COOTuple *preg = new(std::nothrow) COOTuple(0, 0, 0, false, false);
            pipeline_regs_.push_back(preg);
        }
        sel_reg_ = 0;
        tail_bundle_counter_ = 0;
    }

    MergeNetwork::~MergeNetwork() {
        int n_cas_units = cas_units_.size();
        for (int i = 0; i < n_cas_units; i++) {
            delete cas_units_[i];
        }
        
        for (int i = 0; i < n_pipeline_regs_; i++) {
            delete pipeline_regs_[i];
        }
    }

    void MergeNetwork::AddInputReg(COOTuple **reg) {
        int n = input_regs_.size();
        assert(n < n_tuples_per_cycle_);
        input_regs_.push_back(reg);
    }

    void MergeNetwork::AddOutputFIFO(MergeFIFO *fifo) {
        int n = output_fifos_.size();
        assert(n < n_tuples_per_cycle_ * 2);
        output_fifos_.push_back(fifo);
    }

    void MergeNetwork::ConstructMergeNetwork() {
        int n_blocks;
        int block_size; // number of CAS units
        int block_start_pos;
        int n_input_regs, n_output_fifos;
        CAS *cu;
        int line1_index, line2_index;
        int cas_oreg1_index, cas_oreg2_index;
        int cas_ireg1_index, cas_ireg2_index;

        n_input_regs = input_regs_.size();
        n_output_fifos = output_fifos_.size();
        assert(n_input_regs == n_tuples_per_cycle_);
        assert(n_output_fifos == n_tuples_per_cycle_ * 2);

        // structure of pipeline_regs_ (e.g., n_tuples_per_cycle = 8)
        //   pipeline_regs_[0]...[2]: 1st line (connected to input_regs_[0])
        //   pipeline_regs_[3]...[5]: 2nd line (connected to input_regs_[1])
        //   ...
        //   pipeline_regs_[21]...[23]: 8th line (connected to input_regs_[7])
        
        for (int i = 0; i < n_stages_; i++) {
            n_blocks = 1 << i;
            block_size = 1 << (n_stages_ - i - 1);
            for (int j = 0; j < n_blocks; j++) {
                block_start_pos = j * (block_size * 2);
                for (int k = block_start_pos; k < (block_start_pos + block_size); k++) {
                    line1_index = k;
                    line2_index = k + block_size;
                    cas_oreg1_index = line1_index * n_stages_ + i;
                    cas_oreg2_index = line2_index * n_stages_ + i;
                    if (i == 0) {
                        cu = new(std::nothrow) CAS(input_regs_[line1_index],
                                                   input_regs_[line2_index],
                                                   &pipeline_regs_[cas_oreg1_index],
                                                   &pipeline_regs_[cas_oreg2_index],
                                                   clk_cycle_);
                    } else {
                        cas_ireg1_index = cas_oreg1_index - 1;
                        cas_ireg2_index = cas_oreg2_index - 1;
                        cu = new(std::nothrow) CAS(&pipeline_regs_[cas_ireg1_index],
                                                   &pipeline_regs_[cas_ireg2_index],
                                                   &pipeline_regs_[cas_oreg1_index],
                                                   &pipeline_regs_[cas_oreg2_index],
                                                   clk_cycle_);
                    }
                    assert(cu != nullptr);
                    cas_units_.push_back(cu);
                }
            }
        }
    }

    void MergeNetwork::Evaluate() {
        int n_cas_units = cas_units_.size();
        for (int i = 0; i < n_cas_units; i++) {
            cas_units_[i]->Evaluate();
        }

        int curr_cycle = clk_cycle_->GetCurrentCycle();

        // current implementation: tuples in a bundle are all valid or invalid
        bool is_valid_bundle = false;
        int offset = (sel_reg_ == 0)? 0 : n_tuples_per_cycle_;
        for (int i = 0; i < n_tuples_per_cycle_; i++) {
            int preg_index = i * n_stages_ + n_stages_ - 1;
            COOTuple *preg = pipeline_regs_[preg_index];
            if (preg->IsValid()) {
                new_output_data_.push_back(std::make_pair(curr_cycle, std::make_pair(offset + i, preg)));
                is_valid_bundle = true;
            }
        }
        if (is_valid_bundle) {
            // if tail_bundle_counter_ < 2 then
            //   current sel_reg_ = 0 => next sel_reg_ = 1
            //   current sel_reg_ = 1 => next sel_reg_ = 0
            // otherwise
            //   next sel_reg_ = 0 (reset sel_reg_ to 0)
            int next_sel_reg_ = (tail_bundle_counter_ < 2)? 1 - sel_reg_ : 0;
            updated_sel_reg_.push_back(std::make_pair(curr_cycle, next_sel_reg_));
        }

        COOTuple *last_stage_last_preg = pipeline_regs_[n_tuples_per_cycle_ * n_stages_ - 1];
        bool is_tail_bundle = is_valid_bundle && last_stage_last_preg->IsTail();
        if (is_tail_bundle) {
            int next_tail_bundle_counter = (tail_bundle_counter_ < 2)? tail_bundle_counter_ + 1 : 0;
            updated_tail_bundle_counter_.push_back(std::make_pair(curr_cycle, next_tail_bundle_counter));
        }
    }

    void MergeNetwork::Update() {
        int n_cas_units = cas_units_.size();
        for (int i = 0; i < n_cas_units; i++) {
            cas_units_[i]->Update();
        }

        int curr_cycle = clk_cycle_->GetCurrentCycle();
        
        while (!new_output_data_.empty()) {
            std::pair<ClkCycleType, std::pair<int, COOTuple*>> const &item = new_output_data_.front();

            int t = item.first;
            assert(t == curr_cycle);

            int ofifo_id = item.second.first;
            output_fifos_[ofifo_id]->Push(item.second.second);

            new_output_data_.pop_front();
        }

        while (!updated_sel_reg_.empty()) {
            std::pair<ClkCycleType, int> const &item = updated_sel_reg_.front();

            int t = item.first;
            assert(t == curr_cycle);

            sel_reg_ = item.second;

            updated_sel_reg_.pop_front();
        }

        while (!updated_tail_bundle_counter_.empty()) {
            std::pair<ClkCycleType, int> const &item = updated_tail_bundle_counter_.front();

            int t = item.first;
            assert(t == curr_cycle);

            tail_bundle_counter_ = item.second;

            updated_tail_bundle_counter_.pop_front();
        }
    }

} // name space spmspm
