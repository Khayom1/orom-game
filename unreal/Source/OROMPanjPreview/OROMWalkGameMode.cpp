#include "OROMWalkGameMode.h"

#include "OROMWalker.h"

AOROMWalkGameMode::AOROMWalkGameMode()
{
    DefaultPawnClass = AOROMWalker::StaticClass();
}
