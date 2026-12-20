/* A known fault for tools/static.py: the analyzer must report it, otherwise
 * the check is not looking at anything. Never compiled into the package. */
#include <stddef.h>

int canary(int flag) {
  int *p = NULL;
  if (flag) {
    p = &flag;
  }
  return *p; /* null dereference when flag is 0 */
}
