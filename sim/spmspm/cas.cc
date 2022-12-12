#include "cas.h"

namespace spmspm {

    CAS::CAS(COOTuple **in1, COOTuple **in2, COOTuple **out1, COOTuple **out2, ClkCycle *c) :
        input_reg1_(in1),
        input_reg2_(in2),
        output_reg1_(out1),
        output_reg2_(out2),
        clk_cycle_(c) {
        sel_reg_ = 0;
        pipeline_reg1_ = new(std::nothrow) COOTuple(0, 0, 0, false, false);
        pipeline_reg2_ = new(std::nothrow) COOTuple(0, 0, 0, false, false);
        assert((pipeline_reg1_ != nullptr) && (pipeline_reg2_ != nullptr));
    }

    CAS::~CAS() {
        delete pipeline_reg1_;
        delete pipeline_reg2_;
    }

    // 2-to-1 multiplexer
    void CAS::Mux_2to1(COOTuple *in1, COOTuple *in2, int sel, COOTuple *&out) {
        assert(sel == 0 || sel == 1);
        out = (sel == 0)? in1 : in2;
    }

    void CAS::Evaluate() {
        int row_index1 = (*input_reg1_)->GetRowIndex();
        int row_index2 = (*input_reg2_)->GetRowIndex();
        int col_index1 = (*input_reg1_)->GetColIndex();
        int col_index2 = (*input_reg2_)->GetColIndex();
        bool is_valid1 = (*input_reg1_)->IsValid();
        bool is_valid2 = (*input_reg2_)->IsValid();
        bool is_tail1 = (*input_reg1_)->IsTail();
        bool is_tail2 = (*input_reg2_)->IsTail();

        int sel;
        if (is_tail1 && is_tail2) {
            sel = 0;
        } else if (is_tail1) {
            sel = 1;
        } else if (is_tail2) {
            sel = 0;
        } else {
            if (is_valid1 && is_valid2) {
                sel = ((row_index1 < row_index2) ||
                       (row_index1 == row_index2 && col_index1 <= col_index2))? 0 : 1;
            } else if (is_valid1) {
                sel = 1;
            } else if (is_valid2) {
                sel = 0;
            } else {
                sel = 0;
            }
        }

        int curr_cycle = clk_cycle_->GetCurrentCycle();
        
        updated_sel_reg_.push_back(std::make_pair(curr_cycle, sel));
        updated_data_regs_.push_back(std::make_pair(curr_cycle,
                                                    std::make_pair(kCASPipelineReg1, *input_reg1_)));
        updated_data_regs_.push_back(std::make_pair(curr_cycle,
                                                    std::make_pair(kCASPipelineReg2, *input_reg2_)));

        COOTuple *mux1_out, *mux2_out;
        Mux_2to1(pipeline_reg1_, pipeline_reg2_, sel_reg_, mux1_out);
        Mux_2to1(pipeline_reg2_, pipeline_reg1_, sel_reg_, mux2_out);
        updated_data_regs_.push_back(std::make_pair(curr_cycle,
                                                    std::make_pair(kCASOutputReg1, mux1_out)));
        updated_data_regs_.push_back(std::make_pair(curr_cycle,
                                                    std::make_pair(kCASOutputReg2, mux2_out)));
    }

    void CAS::Update() {
        int curr_cycle = clk_cycle_->GetCurrentCycle();
        
        while (!updated_sel_reg_.empty()) {
            std::pair<ClkCycleType, int> const &item = updated_sel_reg_.front();
            
            int t = item.first;
            assert(t == curr_cycle);
            
            sel_reg_ = item.second;
            updated_sel_reg_.pop_front();
        }

        while (!updated_data_regs_.empty()) {
            std::pair<ClkCycleType,
                      std::pair<CASDataRegID, COOTuple*>> const &item = updated_data_regs_.front();

            int t = item.first;
            assert(t == curr_cycle);
            
            CASDataRegID reg_id = item.second.first;
            
            switch (reg_id) {
            case kCASPipelineReg1:
                pipeline_reg1_ = item.second.second;
                break;
            case kCASPipelineReg2:
                pipeline_reg2_ = item.second.second;
                break;
            case kCASOutputReg1:
                *output_reg1_ = item.second.second;
                break;
            default: // kCASOutputReg2
                *output_reg2_ = item.second.second;
                break;
            }
            
            updated_data_regs_.pop_front();
        }
    }

} // name space spmspm
