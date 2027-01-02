#include "cloth_solver.h"
#include "tensor_archive.h"

#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <stdexcept>
#include <vector>

using namespace nedo;

struct Capsule {
  Vec3 a;
  Vec3 b;
  float radius;
};

struct Frame {
  std::vector<Vec3> pins;
  std::vector<Capsule> capsules;
};

static Vec3 point(std::istream &input) {
  Vec3 p;
  if (!(input >> p.x >> p.y >> p.z)) throw std::runtime_error("Missing point");
  return p;
}

static RigidTransform transform(const Vec3 &a, const Vec3 &b) {
  const auto y = (b - a) / length(b - a);
  const Vec3 helper = std::abs(y.x) > .8F ? Vec3{0, 1, 0} : Vec3{1, 0, 0};
  const auto side = cross(helper, y);
  const auto x = side / length(side);
  return {{x, y, cross(x, y)}, (a + b) * .5F};
}

int main(int argc, char **argv) {
  if (argc != 6 && argc != 10) {
    std::cerr << "replay fixture weights iterations wind output [off|self|body|both hz steps seed-pins]\n";
    return 2;
  }
  std::ifstream input(argv[1]);
  int vertices, faces, frames, fps;
  if (!(input >> vertices >> faces >> frames >> fps) || vertices<1 || faces<1 || frames<2 || fps!=30) return 2;
  std::vector<Vec3> initial;
  std::vector<uint8_t> pinned;
  for (int i=0;i<vertices;i++) {
    initial.push_back(point(input));
    int flag = 0;
    input >> flag;
    pinned.push_back(flag != 0);
  }
  std::vector<std::array<int32_t,3>> topology(faces);
  std::vector<PatternTriangle> material(faces);
  for(int f=0;f<faces;f++) {
    for(auto &i:topology[f]) input >> i;
    for(auto &value:material[f]) input >> value;
  }
  const auto pins = std::count(pinned.begin(),pinned.end(),uint8_t{1});
  std::vector<Frame> take(frames);
  for(auto &frame:take) {
    for(int i=0;i<pins;i++) frame.pins.push_back(point(input));
    int count=0;
    input >> count;
    for(int j=0;j<count;j++) {
      Capsule capsule{point(input), point(input), 0.F};
      input >> capsule.radius;
      frame.capsules.push_back(capsule);
    }
  }

  TensorArchive archive;
  NetworkWeights weights;
  ClothModel model;
  if (!archive.load_file(argv[2]).ok() || !weights.load(archive).ok()
      || !build_cloth_model(initial,topology,pinned,ClothMaterial{},model,&material).ok()) {
    std::cerr << "Invalid checkpoint archive or material model\n";
    return 1;
  }
  const std::string mode=argc==10 ? argv[6] : "both";
  if (mode!="off" && mode!="self" && mode!="body" && mode!="both") return 2;
  const bool body_enabled=mode=="body" || mode=="both";
  const int hz=argc==10 ? std::atoi(argv[7]) : 60;
  const int limit=argc==10 ? std::atoi(argv[8]) : 0;
  if (hz<fps || hz%fps!=0 || limit<0) return 2;
  const bool align_pins=argc==10 && std::atoi(argv[9])!=0;
  SolverConfig config;
  config.self_collision=mode=="self" || mode=="both";

  config.iterations=std::atoi(argv[3]);
  config.damping_rate=2.F;
  PhysicsParams physics;
  physics.dt=1.F/static_cast<float>(hz);
  ClothSolver solver(model,weights,physics,config);
  if (align_pins) {
    for (int i=0;i<pins;i++) initial[solver.pin_indices()[i]]=take[0].pins[i];
  }
  solver.reset(initial,std::vector<Vec3>(vertices));
  bool wind=std::atoi(argv[4]) != 0;
  std::ofstream output(argv[5]);
  std::vector<float> times;
  float extension=0.F, penetration=0.F, pinned_error=0.F, motion=0.F;
  size_t hits=0;
  auto past=initial;
  std::vector<Collider> colliders;
  const int substeps=hz/fps;
  const int duration=(frames-1)*substeps+1;
  const int steps=limit ? std::min(duration,limit) : duration;
  int first_pin_error=-1;
  size_t total_truncation=0;
  for(int k=0;k<steps;k++) {
    const Frame &a=take[k/substeps], &b=take[std::min(k/substeps+1,frames-1)];
    const float t=static_cast<float>(k%substeps)/static_cast<float>(substeps);
    std::vector<Vec3> targets;
    for(int i=0;i<pins;i++) targets.push_back(a.pins[i]*(1.F-t)+b.pins[i]*t);
    colliders.resize(a.capsules.size()+1);
    auto &plane=colliders.back();
    plane.shape=ColliderShape::Plane;
    plane.plane_d=.0F;
    for(size_t i=0;i<a.capsules.size();i++) {
      const Capsule &one=a.capsules[i], &two=b.capsules[i];
      const Vec3 start=one.a*(1.F-t)+two.a*t, end=one.b*(1.F-t)+two.b*t;
      auto &c=colliders[i];
      c.shape=ColliderShape::Capsule;
      c.radius=one.radius;
      c.half_height=.5F*length(end-start);
      c.previous=k==0 ? transform(start,end) : c.current;
      c.current=transform(start,end);
    }
    StepControl control;
    control.pin_targets=&targets;
    if (body_enabled) control.colliders=&colliders;
    solver.physics().external_acceleration=(wind && k>16 && k<2*frames-35) ? Vec3{3.F,0.F,1.5F} : Vec3{};
    const auto begin=std::chrono::steady_clock::now();
    const auto step=solver.step(control);
    total_truncation+=step.truncated_vertices;
    times.push_back(std::chrono::duration<float,std::milli>(std::chrono::steady_clock::now()-begin).count());
    const auto &positions=solver.positions();
    if (k==std::max(0,steps-1-hz/2)) past=positions;
    for(size_t i=0;i<positions.size();i++) {
      if (!std::isfinite(positions[i].x) || !std::isfinite(positions[i].y) || !std::isfinite(positions[i].z)) {
        std::cerr << "NeDO non-finite at " << k << "\n";
        return 1;
      }
      if (!pinned[i]) {
        float depth=0.F;
        for(const auto &c:colliders) depth=std::max(depth,-closest_surface(c,c.current,positions[i]).signed_distance);
        hits+=depth>.003F;
        penetration=std::max(penetration,depth);
      }
      output << positions[i].x << ' ' << positions[i].y << ' ' << positions[i].z << '\n';
      if(k==steps-1) {
        const auto difference=length(positions[i]-past[i]);
        motion+=difference*difference;
      }
    }
    for(int i=0;i<pins;i++) {
      const auto id=solver.pin_indices()[i];
      const float error=length(positions[id]-targets[i]);
      pinned_error=std::max(pinned_error,error);
      if (first_pin_error<0 && error>.001F) {
        first_pin_error=k;
        float distance=1e6F;
        int collider=-1;
        for (size_t j=0;j<colliders.size();j++) {
          const auto &c=colliders[j];
          const float d=closest_surface(c,c.current,targets[i]).signed_distance;
          if (d<distance) { distance=d; collider=static_cast<int>(j); }
        }
        std::cout<<"PIN_FIRST step="<<k<<" t="<<k*physics.dt<<" id="<<id
                 <<" collider="<<collider<<" target_distance_mm="<<distance*1000
                 <<" error_mm="<<error*1000<<" truncations="<<step.truncated_vertices
                 <<" target="<<targets[i].x<<','<<targets[i].y<<','<<targets[i].z
                 <<" output="<<positions[id].x<<','<<positions[id].y<<','<<positions[id].z<<"\n";
      }
    }
    for(size_t i=0;i<model.edges.size();i++) {
      const auto edge=model.edges[i];
      extension=std::max(extension,length(positions[edge[0]]-positions[edge[1]])/model.rest_edge_length[i]);
    }
  }
  std::sort(times.begin(),times.end());
  std::cout<<"NEDO_CPU_PASS nodes="<<vertices<<" hz="<<hz<<" contact="<<mode<<" frames="<<times.size()<<" iterations="<<config.iterations
           <<" wind="<<wind<<" p95_ms="<<times[times.size()*95/100]
           <<" max_edge="<<extension<<" max_penetration_mm="<<penetration*1000
           <<" truncated_vertices="<<total_truncation<<" penetrated_samples="<<hits<<" pin_error_mm="<<pinned_error*1000
           <<" final_half_second_rms_mm="<<std::sqrt(motion/vertices)*1000<<"\n";
}
