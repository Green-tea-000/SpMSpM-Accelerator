#ifndef __MERGE_TREE__
#define __MERGE_TREE__

#include "merge_node.h"

namespace spmspm {
    class MergeTree {
    private:
        // number of input sequences
        int n_input_sequences_;

        // e.g. n_input_sequences_ = 8
        //   input sequence #0 => | 2-record |
        //                        | merge    | => |          |
        //   input sequence #1 => | node #0  |    | 4-record |
        //                                        | merge    | => |          |
        //   input sequence #2 => | 2-record |    | node #0  |    |          |
        //                        | merge    | => |          |    |          |
        //   input sequence #3 => | node #1  |                    | 8-record |
        //                                                        | merge    | => output sequence
        //   input sequence #4 => | 2-record |                    | node     |
        //                        | merge    | => |          |    |          |
        //   input sequence #5 => | node #2  |    | 4-record |    |          |
        //                                        | merge    | => |          |
        //   input sequence #6 => | 2-record |    | node #1  |
        //                        | merge    | => |          |
        //   input sequence #7 => | node #3  |

        // e.g. n_input_sequences_ = 8
        //   input_fifos_[0-1]   => input sequence #0
        //   input_fifos_[2-3]   => input sequence #1
        //   input_fifos_[4-5]   => input sequence #2
        //   ...
        //   input_fifos_[14-15] => input sequence #7
        //   output_fifos_[0-15] => output sequence
        std::vector<MergeFIFO *> input_fifos_;
        std::vector<MergeFIFO *> output_fifos_;

        // e.g. n_input_sequences_ = 8
        //   internal_fifos_[0-3]   => store output sequence of 2-record merge node #0
        //                                   (input sequence A of 4-record merge node #0)
        //   internal_fifos_[4-7]   => store output sequence of 2-record merge node #1
        //                                   (input sequence B of 4-record merge node #0)
        //   internal_fifos_[8-11]  => store output sequence of 2-record merge node #2
        //                                   (input sequence A of 4-record merge node #1)
        //   internal_fifos_[12-15] => store output sequence of 2-record merge node #3
        //                                   (input sequence B of 4-record merge node #1)
        //   internal_fifos_[16-23] => store output sequence of 4-record merge node #0
        //                                   (input sequence A of 8-record merge node)
        //   internal_fifos_[24-31] => store output sequence of 4-record merge node #1
        //                                   (input sequence B of 8-record merge node)
        std::vector<MergeFIFO *> internal_fifos_;

        // input flow control at root node
        // e.g. n_input_sequences_ = 8 => root node: 8-record merge node
        int *credit_in_;

        // output flow control at leaf nodes
        // e.g. n_input_sequences_ = 8
        //   credit_out_[0] => input sequence #0 (input sequence A of 2-record merge node #0)
        //   credit_out_[1] => input sequence #1 (input sequence B of 2-record merge node #0)
        //   credit_out_[2] => input sequence #2 (input sequence A of 2-record merge node #1)
        //   credit_out_[3] => input sequence #3 (input sequence B of 2-record merge node #1)
        //   credit_out_[4] => input sequence #4 (input sequence A of 2-record merge node #2)
        //   credit_out_[5] => input sequence #5 (input sequence B of 2-record merge node #2)
        //   credit_out_[6] => input sequence #6 (input sequence A of 2-record merge node #3)
        //   credit_out_[7] => input sequence #7 (input sequence B of 2-record merge node #3)
        std::vector<int *> credit_out_;

        // internal flow control
        // e.g. n_input_sequences_ = 8
        //   credit_internal_[0] => output flow control A of 4-record merge node #0
        //                          (input flow control of 2-record merge node #0)
        //   credit_internal_[1] => output flow control B of 4-record merge node #0
        //                          (input flow control of 2-record merge node #1)
        //   credit_internal_[2] => output flow control A of 4-record merge node #1
        //                          (input flow control of 2-record merge node #2)
        //   credit_internal_[3] => output flow control B of 4-record merge node #1
        //                          (input flow control of 2-record merge node #3)
        //   credit_internal_[4] => output flow control A of 8-record merge node
        //                          (input flow control of 4-record merge node #0)
        //   credit_internal_[5] => output flow control B of 8-record merge node
        //                          (input flow control of 4-record merge node #1)
        std::vector<int *> credit_internal_;

        // e.g. n_input_sequences_ = 8
        //   merge_nodes_[0-3] => 2-record merge nodes
        //   merge_nodes_[4-5] => 4-record merge nodes
        //   merge_nodes_[6]   => 8-record merge nodes
        std::vector<MergeNode *> merge_nodes_;

        ClkCycle *clk_cycle_;

    public:
        MergeTree(SpMSpMConfiguration &config, ClkCycle *c);
        ~MergeTree();

        void AddInputFIFO(MergeFIFO *fifo);
        void AddOutputFIFO(MergeFIFO *fifo);
        void AddCreditIn(int *c);
        void AddCreditOut(int *c);
        void ConstructMergeTree();

        void Evaluate();
        void Update();
    };

} // name space spmspm

#endif // !__MERGE_TREE__
