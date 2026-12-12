/**
 * The trigger runner's semaphore must never exceed its advertised concurrency.
 *
 * Regression: release() used to decrement, wake a waiter, and the waiter
 * incremented again after resuming. A new acquire() could slip in between and
 * exceed the cap (with limit 1 two handlers ran at once).
 */

const { createSemaphore } = require('../src/firebase/triggerRunner');

describe('createSemaphore', () => {
  test('never grants more concurrent holders than the limit', async () => {
    const sem = createSemaphore(1);
    let activeHandlers = 0;
    let maxSeen = 0;
    const order = [];

    const task = async (id) => {
      await sem.acquire();
      try {
        activeHandlers += 1;
        maxSeen = Math.max(maxSeen, activeHandlers);
        order.push(`start-${id}`);
        // Yield across several microtasks/macrotasks so a racing acquire can
        // observe the intermediate state.
        await Promise.resolve();
        await new Promise((resolve) => setTimeout(resolve, 1));
        order.push(`end-${id}`);
      } finally {
        activeHandlers -= 1;
        sem.release();
      }
    };

    await Promise.all([task('a'), task('b'), task('c')]);

    expect(maxSeen).toBe(1);
    // Strict serialisation when the limit is 1.
    expect(order).toEqual(['start-a', 'end-a', 'start-b', 'end-b', 'start-c', 'end-c']);
    expect(sem.active).toBe(0);
  });

  test('grants up to the limit and releases correctly', async () => {
    const sem = createSemaphore(2);
    let activeHandlers = 0;
    let maxSeen = 0;

    const task = async () => {
      await sem.acquire();
      activeHandlers += 1;
      maxSeen = Math.max(maxSeen, activeHandlers);
      await new Promise((resolve) => setTimeout(resolve, 1));
      activeHandlers -= 1;
      sem.release();
    };

    await Promise.all([task(), task(), task(), task()]);

    expect(maxSeen).toBe(2);
    expect(sem.active).toBe(0);
  });
});
