#include "merge_tree.h"

namespace spmm {

    MergeTree::MergeTree(SpMMConfiguration &config, ClkCycle *c) : clk_cycle_(c) {
        n_input_sequences_ = config.GetInt("n_tuples_per_cycle");
        
        int n_stages = (int) std::log2((float)n_input_sequences_);
        // n_input_sequences_ must be a power of 2
        assert(n_input_sequences_ == (1 << n_stages));

        int n_internal_fifos = (n_stages - 1) * n_input_sequences_ * 2;
        for (int i = 0; i < n_internal_fifos; i++) {
            MergeFIFO *f = new(std::nothrow) MergeFIFO(config);
            assert(f != nullptr);
            internal_fifos_.push_back(f);
        }

        credit_in_ = nullptr;

        for (int i = 0; i < n_input_sequences_ - 2; i++) {
            int *credit = new(std::nothrow) int;
            assert(credit != nullptr);
            credit_internal_.push_back(credit);
        }

        for (int i = 0; i < n_stages; i++) {
            int n_mnodes = 1 << (n_stages - i - 1);
            int mnode_tpc = 1 << (i + 1);
            for (int j = 0; j < n_mnodes; j++) {
                MergeNode *mnode = new(std::nothrow) MergeNode(config, mnode_tpc, c);
                assert(mnode != nullptr);
                merge_nodes_.push_back(mnode);
            }
        }
    }

    MergeTree::~MergeTree() {
        int n_internal_fifos = internal_fifos_.size();
        for (int i = 0; i < n_internal_fifos; i++) {
            delete internal_fifos_[i];
        }

        int n_credits = credit_internal_.size();
        for (int i = 0; i < n_credits; i++) {
            delete credit_internal_[i];
        }

        int n_mnodes = merge_nodes_.size();
        for (int i = 0; i < n_mnodes; i++) {
            delete merge_nodes_[i];
        }
    }

    void MergeTree::AddInputFIFO(MergeFIFO *fifo) {
        int n = input_fifos_.size();
        assert(n < 2 * n_input_sequences_);
        input_fifos_.push_back(fifo);
    }

    void MergeTree::AddOutputFIFO(MergeFIFO *fifo) {
        int n = output_fifos_.size();
        assert(n < 2 * n_input_sequences_);
        output_fifos_.push_back(fifo);
    }

    void MergeTree::AddCreditIn(int *c) {
        credit_in_ = c;
    }

    void MergeTree::AddCreditOut(int *c) {
        int n = credit_out_.size();
        assert(n < n_input_sequences_);
        credit_out_.push_back(c);
    }

    void MergeTree::ConstructMergeTree() {
        int n_ififos = input_fifos_.size();
        int n_ofifos = output_fifos_.size();
        int n_ocredits = credit_out_.size();
        int n_mnodes = merge_nodes_.size();

        assert(n_ififos == 2 * n_input_sequences_);
        assert(n_ofifos == 2 * n_input_sequences_);
        assert(credit_in_ != nullptr);
        assert(n_ocredits == n_input_sequences_);
        assert(n_mnodes == n_input_sequences_ - 1);

        int n_stages = (int) std::log2((float)n_input_sequences_);
        int mnode_index = 0;
        int ififo_base_index = 0;
        int ofifo_base_index = 0;
        int icredit_base_index = 0;
        int ocredit_base_index = 0;
        for (int i = 0; i < n_stages; i++) {
            int n = 1 << (n_stages - i - 1);
            int mnode_tpc = 1 << (i + 1);
            for (int j = 0; j < n; j++) {
                MergeNode *mnode = merge_nodes_[mnode_index];
                mnode_index++;

                // input fifos
                if (i == 0) { // leaf nodes
                    for (int k = 0; k < mnode_tpc; k++) {
                        mnode->AddFIFO(input_fifos_[2*mnode_tpc*j + k], kMergeNodeFIFOInA);
                        mnode->AddFIFO(input_fifos_[2*mnode_tpc*j + mnode_tpc + k], kMergeNodeFIFOInB);
                    }
                } else { // other merge nodes
                    for (int k = 0; k < mnode_tpc; k++) {
                        mnode->AddFIFO(internal_fifos_[ififo_base_index + k], kMergeNodeFIFOInA);
                        mnode->AddFIFO(internal_fifos_[ififo_base_index + mnode_tpc + k], kMergeNodeFIFOInB);
                    }
                    ififo_base_index += mnode_tpc * 2;
                }

                // output fifos
                if (i == n_stages - 1) { // root node
                    for (int k = 0; k < mnode_tpc * 2; k++) {
                        mnode->AddFIFO(output_fifos_[k], kMergeNodeFIFOOut);
                    }
                } else { // other merge nodes
                    for (int k = 0; k < mnode_tpc * 2; k++) {
                        mnode->AddFIFO(internal_fifos_[ofifo_base_index + k], kMergeNodeFIFOOut);
                    }
                    ofifo_base_index += mnode_tpc * 2;
                }

                // input flow control
                if (i == n_stages - 1) { // root node
                    mnode->AddCreditIn(credit_in_);
                } else { // other merge nodes
                    mnode->AddCreditIn(credit_internal_[icredit_base_index]);
                    icredit_base_index++;
                }

                // output flow control
                if (i == 0) { // leaf nodes
                    mnode->AddCreditOutA(credit_out_[2*j]);
                    mnode->AddCreditOutB(credit_out_[2*j + 1]);
                } else { // other merge nodes
                    mnode->AddCreditOutA(credit_internal_[ocredit_base_index]);
                    mnode->AddCreditOutB(credit_internal_[ocredit_base_index + 1]);
                    ocredit_base_index += 2;
                }
                
                mnode->ConstructMergeNode();
            }
        }
    }

    void MergeTree::Evaluate() {
        if (clk_cycle_->GetCurrentCycle() > 50294) {
            // std::cout << "[cycle " << clk_cycle_->GetCurrentCycle() << "]\n";
            
            // for (int i = 0; i < (int)input_fifos_.size(); i++) {
            //     if (!input_fifos_[i]->IsEmpty()) {
            //         std::cout << "  input fifo " << i << " is not empty!!!!!\n";
            //     }
            // }
            // for (int i = 0; i < (int)internal_fifos_.size(); i++) {
            //     if (!internal_fifos_[i]->IsEmpty()) {
            //         std::cout << "  internal fifo " << i << " is not empty!!!!!\n";
            //     }
            // }
            // for (int i = 0; i < (int)output_fifos_.size(); i++) {
            //     if (!output_fifos_[i]->IsEmpty()) {
            //         std::cout << "  output fifo " << i << " is not empty!!!!!\n";
            //     }
            // }
            
            // std::cout << "  input credit = " << (*credit_in_) << "\n";
            // for (int i = 0; i < (int)credit_internal_.size(); i++) {
            //     std::cout << "  internal credit [" << i << "] = " << (*credit_internal_[i]) << "\n";
            // }
            // for (int i = 0; i < (int)credit_out_.size(); i++) {
            //     std::cout << "  output credit [" << i << "] = " << (*credit_out_[i]) << "\n";
            // }
        }
        
        int n_mnodes = merge_nodes_.size();
        for (int i = 0; i < n_mnodes; i++) {
            merge_nodes_[i]->Evaluate();
        }
    }

    void MergeTree::Update() {
        int n_mnodes = merge_nodes_.size();
        for (int i = 0; i < n_mnodes; i++) {
            merge_nodes_[i]->Update();
        }
    }
    
} // name space spmm
