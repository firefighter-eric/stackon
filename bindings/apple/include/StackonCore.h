#ifndef STACKON_CORE_H
#define STACKON_CORE_H
#include <stdint.h>
// UTF-8 JSON, borrowed input, owned output. Pass -1 for the public view,
// or a seat number to request just that seat's hole cards.
char * _Nonnull stackon_replay(const char * _Nonnull hand, int32_t seat);
void stackon_free(char * _Nonnull output);
#endif
