import sys
import itertools
import math
import heapq as hq
from collections import deque
from enum import Enum, auto
from Variates import trunc_Geometric, Equilikely
from Arrivals import gen_arrival

# Define Event data types
class EventType(Enum):
    GROUP_ARRIVAL = auto()
    ELEVATOR_STOP = auto()
    ELEVATOR_RETURN = auto()
    
# Define Event class with necessary parameters
class Event:
    def __init__(self, type):
        self.type = type
        self.at = 0
        self.groupSize = 0
        self.elev = []
        self.floor = 0


# Define Person class to store each pedestrian's destination floor and arrival time
class Person:
    def __init__(self, dest, at):
        self.dest = dest
        self.at = at

# Main NES function
def ElevatorNES(nFloors, nElevs, tfile, g, b, a):
   
    # Initialize necessary variables
    E_G = 2.59384 
    m = (2*100/(b+a)/E_G)
    
    # Initialize random number trace file
    try:
        trace = open(tfile, 'r')
    except FileNotFoundError:
        # print(f"Error: The trace file at {tfile} was not found.")
        sys.exit(1)

    
    # Initialize variables for confidence interval estimate
    t_inf = 1.960
    stops, maxQ, delay = Generate(nElevs, nFloors, trace, m, b, a, g)
    # print(arrivals_p_floor)
    n = 1
    # print(f"day {n}: \n\tstops = {stops}\n\tmaxQ = {maxQ}\n\tdelay = {delay}")
    
    # CI Welford initializations
    avgStops = stops
    CI_maxQ = maxQ
    CI_delay = delay
    w_maxQ = CI_maxQ*0.05
    w_delay = CI_delay*0.05
    v_maxQ = 0
    v_delay = 0
    
    # Main confidence interval loop
    while (n < 40) or (t_inf * math.sqrt(v_maxQ/n) > w_maxQ * math.sqrt(n-1)) or (t_inf * math.sqrt(v_delay/n) > w_delay * math.sqrt(n-1)) :
        stops, maxQ, delay = Generate(nElevs, nFloors, trace, m, b, a, g)
        n += 1
        # print(f"day {n}: \n\tstops = {stops}\n\tmaxQ = {maxQ}\n\tdelay = {delay}")
        # stops Welford
        # avgStops += (stops - avgStops) / n
        
        # maxQ Welfords
        if (n < 40) or (t_inf * math.sqrt(v_maxQ/n) > w_maxQ * math.sqrt(n-1)):
            d = maxQ - CI_maxQ
            v_maxQ += (d**2)*((n-1)/n)
            CI_maxQ += d/n
            w_maxQ = CI_maxQ*0.05
        
        # delay Welfords
        if (n < 40) or (t_inf * math.sqrt(v_delay/n) > w_delay * math.sqrt(n-1)):
            d = delay - CI_delay
            v_delay += (d**2)*((n-1)/n)
            CI_delay += d/n
            w_delay = CI_delay*0.05

    # print(f"CI_maxQ = {CI_maxQ}, w_maxQ = {w_maxQ}, lower = {CI_maxQ-w_maxQ}, upper {CI_maxQ+w_maxQ}")
    # print(f"CI_maxQ = {CI_delay}, w_maxQ = {w_delay}, lower = {CI_delay-w_delay}, upper {CI_delay+w_delay}")
    
    return avgStops, CI_maxQ-w_maxQ, CI_maxQ+w_maxQ, CI_delay-w_delay, CI_delay+w_delay, n
    

# Generation function to run the Elevator NES simulation for 1 day and output the resultant per-day measures
def Generate(nElevs, nFloors, trace, m, b, a, g):
    
    # Initialize counter needed for priority queue
    counter = itertools.count()
    
    # Initialize event list and Simulation clock
    eventList = []
    t = 0
    
    # Initialize ground floor queue for pedestrians and set the number of free elevators to the total number of elevators
    peopleQueue = deque()
    freeElevs = nElevs
    
    # For logging
    iPass = 0
    stops = 0
    maxQ = 0
    delay = 0
    # arrivals_p_floor = [0 for _ in range(nFloors)]
    
    # "Priming the pump" with first group arrival for each floor
    for floor in range(1, nFloors+1):
        firstArrival = Event(EventType.GROUP_ARRIVAL)
        firstArrival.at = gen_arrival(trace, p_i(floor, b, a, g)-b, m, p_i(floor, b, a, g), b, a)
        # print(f"floor = {floor}, .at = {firstArrival.at}")
        firstArrival.groupSize = trunc_Geometric(0.65, 1, 8, trace)
        firstArrival.floor = floor
        hq.heappush(eventList, (firstArrival.at, next(counter), firstArrival))
    
    while (len(eventList) > 0) :
        # Get next event and set time
        _, _, event = hq.heappop(eventList)
        t = event.at
        
        # MAXQ value update
        if (len(peopleQueue) > maxQ): maxQ = len(peopleQueue)
        
        # PROCESS EVENT (GROUP_ARRIVAL)
        if event.type == EventType.GROUP_ARRIVAL:
            for _ in range(event.groupSize):
                peopleQueue.append(Person(event.floor, t))

            floorArrival = event
            floorArrival.at = gen_arrival(trace, t, m, p_i(event.floor, b, a, g), b, a)
            if floorArrival.at != None:
                floorArrival.groupSize = trunc_Geometric(0.65, 1, 8, trace)
                hq.heappush(eventList, (floorArrival.at, next(counter), floorArrival))

        # PROCESS EVENT (ELEVATOR_STOP)
        elif event.type == EventType.ELEVATOR_STOP:
            # arrivals_p_floor[event.floor-1] += 1
            nExit = []
            while (event.elev and event.elev[0].dest == event.floor) :
                nExit.append(event.elev.pop(0))
            
            # Welford Accumulators for AVGDELAY and STDDELAY per passenger
            optDelay = opt_delay(event.floor)
            for j in range(len(nExit)):
                iPass += 1
                tot_delay = t - nExit[j].at + enterExit(len(nExit))
                normDelay = (tot_delay - optDelay)/optDelay
                d = normDelay - delay
                delay += d/iPass
            
            if not event.elev:
                elevReturn = Event(EventType.ELEVATOR_RETURN)
                elevReturn.at = t + enterExit(len(nExit)) + move_elevator(event.floor)
                hq.heappush(eventList, (elevReturn.at, next(counter), elevReturn))
            else:
                nextStop = Event(EventType.ELEVATOR_STOP)
                nextStop.floor = event.elev[0].dest
                nextStop.at = t + enterExit(len(nExit)) + move_elevator(nextStop.floor-event.floor)
                nextStop.elev = event.elev
                hq.heappush(eventList, (nextStop.at, next(counter), nextStop))

            stops += 1
        
        # PROCESS EVENT (ELEVATOR_RETURN)
        elif event.type == EventType.ELEVATOR_RETURN:
            freeElevs += 1
            stops += 1

        # Elevator dispatch
        if freeElevs and peopleQueue:
            elevs = round_robin(peopleQueue, freeElevs)
            freeElevs -= len(elevs)
            for e in elevs:
                elevStop = Event(EventType.ELEVATOR_STOP)
                elevStop.floor = e[0].dest
                elevStop.at = t + enterExit(len(e)) + move_elevator(elevStop.floor)
                elevStop.elev = e
                hq.heappush(eventList, (elevStop.at, next(counter), elevStop))
    
    
    return stops/nElevs, maxQ, delay


# Helper function for elevator movement time between h floors
def move_elevator(h):
    if h == 1: return 8
    else: return (2*8 + 5*(h-2))

# Helper function for pedestrian enter and exit times based on the number of people n
def enterExit(n):
    times = [3, 5, 7, 9, 11, 13, 15, 17, 19, 22]
    return times[n-1]

# Function to distribute people in the people queue among the available number of free elevators
# Returns a list of elevators, each with a list of occupants
def round_robin(queue, nfree):
    j = 0
    elevs = [[] for _ in range(nfree)]
    max_alloc = nfree*10
    while (max_alloc > 0 and queue):
        elevs[j].append(queue.popleft())
        j = (j+1) % nfree
        max_alloc -= 1

    elevs = [sorted(e, key=lambda x: x.dest) for e in elevs if len(e)]

    return elevs

# Helper function for calculating the optimal delay time based on a pedestrian's destination floor
def opt_delay(floor):
    return 6 + move_elevator(floor)

# Helper function for calculating the time of peak arrival rate based on floor
def p_i(i, b, a, g):
    if i == 1: return b
    else: return b + g*(b+a)*(i-1)