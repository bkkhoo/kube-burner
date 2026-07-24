#!/usr/bin/python3
#
# reference:
#   https://qxf2.com/blog/generate-cpu-load/
#   https://stackoverflow.com/questions/7044044/an-efficient-way-of-making-a-large-random-bytearray

import math
import multiprocessing
import random
import time

def generate_random_cpu_load():
    start_time = time.time()
    while True:
        if random.randrange(0, 2) == 0:                         # 1 in 3 chance of doinng nothing
            time.sleep(1)
        else:
            utilization = random.randrange(10, 50) / 100.0
            while time.time() - start_time < utilization:
                _ = math.sqrt(1000000007)                       # calculate square root of 10 digit prime number
            time.sleep(1 - utilization)
        start_time += 1

def generate_random_memory_load(min_memory, max_memory):
    while True:
        size_in_bytes = random.randint(min_memory, max_memory)
        dummy_data = bytearray(size_in_bytes)
        time.sleep(random.randint(15, 30))                      # hold the allocated memory for 15-30 seconds
        del dummy_data                                          # free allocated memory

def get_free_memory():
    free_mem_in_bytes = 1 * 1024 * 1024 * 1024                  # default assume 1gb free
    with open('/proc/meminfo') as file:
        for line in file:
            if 'MemFree' in line:
                free_mem_in_bytes = int(line.split()[1]) * 1024
                break
    return free_mem_in_bytes

if __name__=='__main__':
    cpu_count = multiprocessing.cpu_count()
    free_memory = get_free_memory()
    min_memory = int(free_memory * 0.3)                         # use between 30-80% of free memory
    max_memory = int(free_memory * 0.8)
    processes = []
    for _ in range (cpu_count):
        proc = multiprocessing.Process(target=generate_random_cpu_load)
        proc.start()
        processes.append(proc)
    proc = multiprocessing.Process(target=generate_random_memory_load, args=(min_memory,max_memory,))
    proc.start()
    processes.append(proc)
    for process in processes:
        process.join()
