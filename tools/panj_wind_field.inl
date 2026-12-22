// Shared scalar code: pasted inside the UE Custom material node and compiled by the C++ fixture.
// Units: world positions cm, time s, packed source strength and root mask in [0,1].
struct PanjWindField
{
    float sat(float x) { return min(max(x,0.f),1.f); }
    float waveSmooth(float x) { x=sat(x);return x*x*(3.f-2.f*x); }
    float length2(float x,float y) { return sqrt(x*x+y*y); }
    float walkFall(float x,float y,float z) {
        return waveSmooth(1.f-length2(x,y)/145.f)*waveSmooth(1.f-abs(z)/135.f);
    }
    float carFall(float x,float y,float z,float dx,float dy,float power) {
        float along=x*dx+y*dy;
        float across=-x*dy+y*dx;
        return waveSmooth(1.f-abs(along)/(along<0.f?310.f+340.f*sat(power):150.f))
            * waveSmooth(1.f-abs(across)/740.f)
            * waveSmooth(1.f-abs(z)/155.f);
    }
    // Out xyz are separate parameters to keep this exact field executable outside the engine.
    void bend(float x,float y,float z,float time,float rootTip,float cameraDistance,
         float wx,float wy,float wz,float wpower,float wdx,float wdy,
         float cx,float cy,float cz,float cpower,float cdx,float cdy,
         PANJ_OUT_FLOAT(ox),PANJ_OUT_FLOAT(oy),PANJ_OUT_FLOAT(oz))
    {
        float t=sat(rootTip);
        float lod=waveSmooth((7200.f-cameraDistance)/2200.f);
        float weight=t*t*lod;
        float spatial=x*.0055f+y*.0041f;
        float coarse=.5f+.5f*sin(time*2.55f+spatial);
        float detail=sin(time*4.90f+x*.017f-y*.013f);
        float breeze=.95f+2.65f*coarse+.38f*detail;
        float bx=breeze*.8660254f, by=breeze*.5f;
        float dx=x-wx,dy=y-wy,dz=z-wz;
        float walk=9.0f*sat(wpower)*walkFall(dx,dy,dz);
        float radial=1.f/max(32.f,length2(dx,dy));
        bx+=walk*(dx*radial*.6f+wdx*.4f);
        by+=walk*(dy*radial*.6f+wdy*.4f);
        dx=x-cx;dy=y-cy;dz=z-cz;
        float car=13.f*sat(cpower)*carFall(dx,dy,dz,cdx,cdy,cpower);
        float side=-dx*cdy+dy*cdx;
        float curve=2.f*sat(.5f+side/220.f)-1.f;
        bx+=car*(cdx*.63f-cdy*curve*.37f);
        by+=car*(cdy*.63f+cdx*curve*.37f);
        float norm=length2(bx,by);
        float limit=min(1.f,12.f/max(.001f,norm));
        ox=weight*bx*limit;oy=weight*by*limit;
        oz=-weight*min(norm,12.f)*.23f;
    }
};
