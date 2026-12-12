import sys
import itertools
import heapq as hq
from collections import deque
from enum import Enum, auto
from Variates import trunc_Exponential, trunc_Geometric, Equilikely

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
def ElevatorNES(nfloor, nelev, tfile, ndays):

    # Initialize given input parameters and counter needed for priority queue
    nfloors = nfloor
    nelevs = nelev
    ndays = ndays
    counter = itertools.count()
    
    # Initialize random number trace file
    try:
        trace = open(tfile, 'r')
    except FileNotFoundError:
        # print(f"Error: The trace file at {tfile} was not found.")
        sys.exit(1)
    
    # Initialize event list and Simulation clock
    eventList = []
    t = 0
    
    # Initialize ground floor queue for pedestrians and set the number of free elevators to the total number of elevators
    peopleQueue = deque()
    freeElevs = nelevs

    # For Reporting
    i = 0
    stops = 0
    maxQ = 0
    iPass = 0
    avgDelay = 0
    stdDelay = 0
    
    # Loop through given number of days
    for _ in range(ndays):
        
        # Iterate daily counter
        i += 1

        # Initialize day parameters
        totPeople = 100*nfloors
        setF = [[i+1, 100] for i in range(nfloors)]
        
        # Day Reporting
        nStops = 0
        maxQ = 0
        
        # "Priming the pump" with first group arrival
        firstArrival = Event(EventType.GROUP_ARRIVAL)
        firstArrival.at = trunc_Exponential(10, 2, 90, trace)
        firstArrival.groupSize = trunc_Geometric(0.65, 1, 8, trace)
        totPeople -= firstArrival.groupSize
        hq.heappush(eventList, (firstArrival.at, next(counter), firstArrival))
        
        # Main NES while loop
        while (len(eventList) > 0) :
            # Get next event and set time
            _, _, event = hq.heappop(eventList)
            t = event.at
            
            # MAXQ value update
            if (len(peopleQueue) > maxQ): maxQ = len(peopleQueue)
            
            # PROCESS EVENT (GROUP_ARRIVAL)
            if event.type == EventType.GROUP_ARRIVAL:
                for _ in range(event.groupSize):
                    ind = Equilikely(0, len(setF)-1, trace)
                    p = Person(setF[ind][0], t)
                    peopleQueue.append(p)
                    setF[ind][1] -= 1
                    if setF[ind][1] == 0:
                        setF.pop(ind)

                if totPeople:
                    nextGroup = Event(EventType.GROUP_ARRIVAL)
                    nextGroup.at = t + trunc_Exponential(10, 2, 90, trace)
                    nextGroup.groupSize = trunc_Geometric(0.65, 1, min(totPeople,8), trace)
                    totPeople -= nextGroup.groupSize
                    hq.heappush(eventList, (nextGroup.at, next(counter), nextGroup))

            # PROCESS EVENT (ELEVATOR_STOP)
            elif event.type == EventType.ELEVATOR_STOP:
                nExit = []
                while (event.elev and event.elev[0].dest == event.floor) :
                    nExit.append(event.elev.pop(0))
                
                # Welford Accumulators for AVGDELAY and STDDELAY per passenger
                optDelay = opt_delay(event.floor)
                for j in range(len(nExit)):
                    iPass += 1
                    tot_delay = t - nExit[j].at + enterExit(len(nExit))
                    normDelay = (tot_delay - optDelay)/optDelay
                    d = normDelay - avgDelay
                    avgDelay = avgDelay + d/iPass
                    stdDelay = stdDelay + (d**2)*((iPass-1)/iPass)
                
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

                nStops += 1
            
            # PROCESS EVENT (ELEVATOR_RETURN)
            elif event.type == EventType.ELEVATOR_RETURN:
                freeElevs += 1
                nStops += 1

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

        # Welford Accumulators for STOPS and MAXQ
        avgStops = nStops/nelevs
        stops = stops + (1/i)*(avgStops - stops)
        maxQ = maxQ + (1/i)*(maxQ - maxQ)

    return stops, maxQ, avgDelay, (stdDelay/iPass)**0.5
    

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