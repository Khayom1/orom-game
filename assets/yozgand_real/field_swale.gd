extends RefCounted
## Original game drainage, not surveyed waterways. Local metres (X east, Z south).
## Two lane gutters meet a shared field collector that dies in a low soil patch.
## Height follows the unchanged DEM and collision, never a straight graded ditch.
const WEST := [[34.85,-322.53],[33.,-332.],[34.,-345.],[34.,-357.]]
const EAST := [[121.93,-367.77],[108.,-366.],[95.,-363.],[80.,-361.],[64.,-358.],[52.,-357.],[42.,-357.],[34.,-357.]]
const COLLECTOR := [[34.,-357.],[32.,-367.],[32.,-375.],[30.,-380.],[28.,-385.],[28.,-390.]]
const LINES := [WEST,EAST,COLLECTOR]
const HALF_M := [0.29,0.32,0.52]
