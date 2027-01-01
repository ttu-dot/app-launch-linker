#include "../Engine.hpp"
#include <cassert>
#include <iostream>
using E = Engine;
int main() {
    for(int mask=0; mask<8; ++mask) for(int state=0; state<4; ++state) {
        E e;
        if(state==2) assert(e.update(0,true,0)==E::start);
        if(state==3) {
            e.update(0,false,1);
            assert(e.update(3,false,1)==E::stop);
        }
        auto a=e.update(4,mask!=0,state%2);
        assert(a==((mask && !state)?E::start:E::none));
        assert(bool(e.due)==(!mask && state==1));
        if(state>=2) assert(e.pending==(state==2?E::start:E::stop));
    }
    E e;
    assert(e.update(0,true,0)==E::start);
    for(int i=0;i<100;++i) assert(!e.update(1,true,0));
    e.update(2,false,5,false,false,3,false);
    assert(e.pending==E::start);
    e.update(3,false,5);
    assert(e.due==6);
    assert(!e.update(6,true,5));
    assert(!e.due);
    e.update(7,false,5);
    e.update(9,false,5,true);
    assert(!e.due && !e.update(14,false,5,true));
    e.update(15,false,5,false,false,5);
    assert(!e.update(19,false,5));
    assert(e.update(20,false,5)==E::stop);
    assert(!e.update(21,true,5));
    assert(e.update(22,true,0)==E::start);
    e.update(23,true,6);
    for(int t=24;t<1000;t++) assert(!e.update(t,true,0));
    assert(e.issue==E::disappeared);
    assert(e.update(1000,true,0,false,true)==E::start);
    e.fail();
    assert(!e.update(1100,true,0) && e.issue==E::launchFailed);
    e.update(1101,false,0);
    assert(e.update(1102,true,0)==E::start);
    assert(!e.update(1117,true,0) && e.issue==E::launchFailed);
    e.update(1200,false,9);
    e.update(1202,false,10);
    assert(!e.update(1203,false,10));
    assert(e.update(1205,false,10)==E::stop);
    e.fail();
    assert(!e.update(1300,false,10) && e.issue==E::quitFailed);
    e.update(1301,false,10,false,true);
    assert(e.update(1304,false,10)==E::stop);
    assert(!e.update(1320,false,10) && e.issue==E::quitFailed);
    assert(!e.update(1321,true,10));
    assert(e.update(1322,true,0)==E::start);
    assert(!e.update(1323,false,11,true));
    assert(!e.due);
    E race;
    assert(race.update(0,true,0)==E::start);
    race.update(1,true,23,false,false,3,false);
    assert(race.pending==E::start);
    assert(!race.update(2,true,0));
    assert(race.pending==E::none && race.issue==E::disappeared);
    assert(race.update(3,true,0,false,true)==E::start);
    std::cout<<"32 snapshots + virtual clock races passed\n";
}
