# SP 25 TEST CASES

## Coremark
* Industry standard benchmarking suite

## FFT
* Performs Fast Fourier Transform on multiple input signals
* Utilizes arithmetic units heavily
* Recursive control flow

## Mergesort
* Performs merge sort on multiple input arrays
* Many data-dependent branches
* Many loads/stores
* Recursive control flow
 
## AES-SHA
* Performs AES encryptions and SHA-256 hash on input stream
* Has data reuse
* Utilizes arithmetic units heavily
* Expresses good ILP
* Many loads/stores, with high memory-level parallelism
  
## Compression
* Perfroms Huffman Compression on a random string from Mary Shelley's Frankenstein
* Low data reuse
* Large loops with data-dependent accesses. 
* Link to full text of Frankenstein: https://www.gutenberg.org/ebooks/84