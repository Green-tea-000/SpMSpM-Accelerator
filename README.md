# Sparse Matrix Processing

FPGA-based sparse matrix processing and sparse-sparse matrix multiplication (SpMSpM) research codebase.

This project is licensed under the MIT License. See `LICENSE` for details.

This project is based on the following papers:
- DMSA: An Efficient Architecture for Sparse-Sparse Matrix Multiplication Based on Distribute-Merge Product Dataflow (IEEE TVLSI 2025) https://ieeexplore.ieee.org/document/10974734/
- Efficient COO to CSR Conversion for Accelerating Sparse Matrix Processing on FPGA (ICCE 2024) https://ieeexplore.ieee.org/document/10444348/
- Sparse-Sparse Matrix Multiplication Accelerator on FPGA featuring Distribute-Merge Product Dataflow (ASP-DAC 2024) https://ieeexplore.ieee.org/document/10473865/

Directory structure:
```
sparse/
  fpga/  # Build instructions and main implementation
  sim/
  test/
```
Citation:
If you use this project in academic work, please cite the papers listed above. Use the official BibTeX entries provided by the publisher for each paper.
