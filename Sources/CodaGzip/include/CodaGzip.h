#ifndef CODA_GZIP_H
#define CODA_GZIP_H

// CUSTOM: coda02-port — expose bounded gzip decompression for importing Coda-02 LXMC playlists on iOS.
#include <stddef.h>
#include <stdint.h>

int coda_gzip_decompress(const uint8_t *input, size_t input_length,
                         uint8_t *output, size_t output_capacity,
                         size_t *output_length);

#endif
