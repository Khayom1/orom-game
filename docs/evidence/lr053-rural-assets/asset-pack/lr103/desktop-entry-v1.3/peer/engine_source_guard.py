#!/usr/bin/env python3
"""Read Godot 4.6.3-stable primary source bytes; no import, compile or engine."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import sys

REV="35e80b3a8822a9df9be390814b62f44c0a9c69e8"
PINS={
 "main/main.cpp":("7dc15057ad96bfa86b16ba99621ef1289e074656","a286542613447670ac3a8b409ae8af0a2dea3bb63b9a8829dfb4d4a3f7879c6a"),
 "scene/main/viewport.cpp":("996d44455b3a9d1257939d6b0da061dc29d5ab05","8499322e9bba800abbd4e930a5dd578c549a950c7f993ce5c2dd207f58b93cf2"),
 "scene/gui/subviewport_container.cpp":("9e885e9d62923ead982563436c53ce8149df0b5d","98e01b45199dfa05af18f0c04fab2479d2a3233befc73c638aed4aacc3f02b0f"),
 "scene/main/scene_tree.cpp":("78e2181da18e6792ba51b318365fd4ee5f08a27d","ff390847c015422bfdb1f4401bc393ddedb1d04f327cc320e298ba700bbd8394"),
 "scene/main/window.cpp":("c8e2f057208bc40f3ddad992a3361d9e49ff43f6","51b253a12011693f897026be8b391c9f73ea71018d730ee0dbfba3abaf7b5a76"),
 "scene/main/node.cpp":("d723df77185ac685c97fb42f63b90b01f874063f","8dab5a0fa28d1194c890585e2a361388a3a9cfff1a59822f74868a4e2b0c7ce0"),
 "core/input/input.cpp":("c75079206c90e8c0201bf98c8c7ffc4ca9d85e6a","c2ec4684246468aeb0face98e5d9c071dac0372ded16aff6a943c15663ae89de"),
 "core/object/message_queue.cpp":("eb2066ecf58c6b2f059b9bc38d7a27711a6f132e","7fc67521b46e1e94003cd60ec0a4909bcda910f91301fdd78823cfe9f49ab1ac"),
 "core/object/object.cpp":("af26407a73cac03fe42a40fcbfcf8b8bacab2192","26ed56deaaf5d8f85729387437b80de99c3feb506b61ab934cf8f2a0eabbc719"),
 "doc/classes/Input.xml":("b593b3a616ec1da60e9c4f9ec31fd5955730ef3f","8504dff202225f26b7f842cc63fa30a97d35879009bb11ab1930478e5ebaa846"),
}

def need(ok,label):
    if not ok: raise ValueError(label)

def verify(source):
    report={}
    files={}
    source=Path(source).absolute()
    need(source==source.resolve(),"linked primary root")
    for path,(blob,sha) in PINS.items():
        leaf=source/path
        need(leaf==leaf.resolve() and leaf.is_file() and leaf.stat().st_size<2**20,"unsafe source "+path)
        b=leaf.read_bytes()
        need(hashlib.sha256(b).hexdigest()==sha and hashlib.sha1(f"blob {len(b)}\0".encode()+b).hexdigest()==blob,
             "unverified exact primary source "+path)
        files[path]=b.decode()
    def ordered(file, prefix, key, desc, *tokens):
        s=files[file]
        found=re.search(r"(?m)^.*"+re.escape(prefix)+r".*[{>]\s*$",s)
        need(found is not None,"missing upstream scope "+prefix)
        stop=s.find("\n}",found.start())
        check_content=s[found.start():stop if stop>=0 else len(s)]
        start=0;lines=[]
        for token in tokens:
            pos=check_content.find(token,start)
            need(pos>=0,"missing actual engine behavior "+key+": "+token)
            lines.append(s.count("\n",0,found.start()+pos)+1)
            start=pos+len(token)
        report[key]={"fact":desc,"path":file,"lines":lines,
                     "source":f"https://github.com/godotengine/godot/blob/{REV}/{file}#L{min(lines)}-L{max(lines)}"}
    v="scene/main/viewport.cpp";c="scene/gui/subviewport_container.cpp";t="scene/main/scene_tree.cpp"
    no="scene/main/node.cpp";w="scene/main/window.cpp";i="core/input/input.cpp";m="core/object/message_queue.cpp"
    obj="core/object/object.cpp";doc="doc/classes/Input.xml"
    ordered(v,"Viewport::push_input","viewport_dispatch",
            "Disabled viewport returns before dispatch. Thereafter raw input precedes GUI and unhandled dispatch.",
            "disable_input || disable_input_override", "CALL_INPUT_TYPE_INPUT", "_gui_input_event", "_push_unhandled_input_internal")
    ordered(v,"Viewport::push_input","viewport_handled_local",
            "When handling is nonlocal, push_input resets the ancestor window's handled flag as well as its own.",
            "local_input_handled = false", "if (!handle_input_locally)", "vp->local_input_handled = false")
    ordered(v,"Viewport::set_disable_input(","disable_reentrant_gui",
            "Disabling first drops mouse focus and permits synchronous GUI release before the disable bit is assigned.",
            "_drop_mouse_focus()", "disable_input = p_disable")
    ordered(v,"Viewport::_drop_mouse_focus","synth_gui_release",
            "Dropped mouse focus sends a synthetic mouse-up directly to focused Control, not through Viewport::push_input.",
            "set_pressed(false)", "DEVICE_ID_INTERNAL", "_call_gui_input")
    ordered(c,"SubViewportContainer::_propagate_nonpositional_event","container_nonpositional",
            "The container can forward keyboard/nonpositional input via input/unhandled, not only through the GUI hit path.",
            "_is_propagated_in_gui_input", "_propagate_input_event", "_send_event_to_viewports")
    ordered(c,"SubViewportContainer::gui_input","container_positional",
            "The container handles separately routed positional GUI input and can forward it with a transform.",
            "_is_propagated_in_gui_input", "_propagate_input_event", "_send_event_to_viewports")
    ordered(c,"SubViewportContainer::_send_event_to_viewports","container_forward",
            "A container may call push_input on a child that is not explicitly disabled.",
            "is_input_disabled()", "push_input")
    ordered(i,"Input::_parse_input_event_impl","global_raw_before_dispatch",
            "The event updates physical-key singleton state before dispatching to the scene.",
            "physical_keys_pressed.insert", "event_dispatch_function(p_event)")
    ordered(i,"Input::flush_buffered_events","input_flush_can_dispatch",
            "Flushing repeatedly parses buffered input and can synchronously cause callbacks; it is not a silent drop.",
            "while (buffered_events.front())", "buffered_events.pop_front()", "_parse_input_event_impl")
    ordered(m,"CallQueue::flush","deferred_not_frame_barrier",
            "The queue loop uses the live page count/extent and dispatches calls while temporarily unlocked; deferred work can share the same flush.",
            "while (i < pages_used && offset < page_bytes[i])", "UNLOCK_MUTEX", "_call_function", "LOCK_MUTEX")
    ordered(obj,"Object::emit_signalp","signal_delivery",
            "Default signal listeners run in the emitting stack; only explicitly deferred connections use the message queue.",
            "flags & CONNECT_DEFERRED", "push_callablep", "callable.callp")
    ordered(t,"SceneTree::process(double","idle_order",
            "Process-frame signal and two deferred flushes precede pending scene attach in the process loop.",
            'emit_signal(SNAME("process_frame"))', "MessageQueue::get_singleton()->flush()", "_process(false)",
            "MessageQueue::get_singleton()->flush()", "_flush_scene_change()")
    ordered(t,"SceneTree::physics_process(double","physics_order",
            "The physics-frame signal precedes physics node processing; a deferred flush follows.",
            'emit_signal(SNAME("physics_frame"))', "_process(true)", "MessageQueue::get_singleton()->flush()")
    ordered(t,"SceneTree::change_scene_to_node(","scene_detached_then_pending",
            "A valid request can remove the old current scene immediately while merely recording the next scene ID.",
            "pending_new_scene_id.is_valid()", "root->remove_child(current_scene)", "pending_new_scene_id = p_node->get_instance_id()")
    ordered(t,"SceneTree::_flush_scene_change","scene_confirmed",
            "Scene completion is distinct from request: root attaches the queued node and emits scene_changed.",
            "current_scene = pending_new_scene", "root->add_child(pending_new_scene)", 'emit_signal(SNAME("scene_changed"))')
    ordered(w,"Window::_event_callback","window_close_order",
            "The close window notification propagates before close_requested is emitted.",
            "WINDOW_EVENT_CLOSE_REQUEST", "NOTIFICATION_WM_CLOSE_REQUEST", 'emit_signal(SNAME("close_requested"))')
    ordered(w,"Window::_propagate_window_notification","window_parent_notification",
            "Window event visits parent before descendants, traverses a SubViewport node and stops at nested Window.",
            "p_node->notification", "Object::cast_to<Window>", "_propagate_window_notification(child")
    ordered(t,"SceneTree::_main_window_close","auto_quit_enabled",
            "SceneTree quits when the close listener runs and the auto-accept flag is set.",
            "if (accept_quit)", "_quit = true")
    ordered(t,"SceneTree::_notification","pause_propagates",
            "Application pause/resume and focus notifications propagate from root to descendants.",
            "NOTIFICATION_APPLICATION_RESUMED", "NOTIFICATION_APPLICATION_PAUSED",
            "NOTIFICATION_APPLICATION_FOCUS_OUT", "get_root()->propagate_notification")
    ordered(no,"Node::propagate_notification","pause_parent_before_children",
            "Notification visits parent then children while direct children are blocked against reentrant mutation.",
            "data.blocked++", "notification(p_notification)", "propagate_notification(p_notification)", "data.blocked--")
    ordered(no,"Node::_propagate_exit_tree","exit_owner_before_tree_pointer_null",
            "The synchronous script _exit_tree runs while the original tree/current scene can still be owned; Node clears its tree only later.",
            "GDVIRTUAL_CALL(_exit_tree)", "data.tree->node_removed(this)", "data.tree = nullptr")
    ordered(t,"SceneTree::node_removed","current_scene_cleared_on_remove",
            "Removing the current node clears the current-scene pointer.",
            "current_scene == p_node", "current_scene = nullptr")
    ordered("main/main.cpp","Main::iteration()","agile_input_pump_frame_counter",
            "When agile input flushing is enabled, main loop dispatches pending buffered input before node processing and increments frame count at iteration end.",
            "is_agile_input_event_flushing()", "flush_buffered_events()", "get_main_loop()->process(", "_process_frames++")
    need("global input state" in files[doc] and "Viewport.set_input_as_handled" in files[doc],"missing exact public Input docs")
    report["singleton_not_filtered"]={"path":doc,"fact":"Viewport handled/UI accepted does not reset global singleton state.",
        "source":f"https://github.com/godotengine/godot/blob/{REV}/{doc}#L8"}
    return {"tag":"4.6.3-stable","commit":REV,"primary_blobs":{p:{"git_blob":row[0],"sha256":row[1]} for p,row in PINS.items()},
            "observations":report,"native_engine_executed":False,"installed_binary_identity_verified":False,
            "provenance":"Exact tagged source semantics only; not evidence of any deployed or installed binary."}

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("--source",type=Path,required=True)
    print(json.dumps(verify(p.parse_args().source),indent=2,sort_keys=True))

if __name__=="__main__":
    try: main()
    except (ValueError,OSError) as e:
        print("REFUSE: "+str(e),file=sys.stderr)
        sys.exit(2)
