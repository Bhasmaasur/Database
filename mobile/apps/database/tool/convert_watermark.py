"""Convert the pinned FODUU U-Net weights into 8-bit weight ONNX. No pickle loading.
Usage: python tool/convert_watermark.py model.pth assets/models/watermark-v1.onnx (numpy, onnx)
"""
import hashlib
import sys
import zipfile
import numpy as np
import onnx
from onnx import helper as h, numpy_helper as nh, TensorProto as T

sha = "dfceb0199f80877802c6f0c5abf412f39ee82a634cbbcf072d05ce7c06e33d3b"
with open(sys.argv[1], "rb") as src:
    if hashlib.file_digest(src, "sha256").hexdigest() != sha:
        raise ValueError("Expected FODUU Watermark_Removal e75b840 model.pth")
archive = zipfile.ZipFile(sys.argv[1])
nodes, weights = [], []
def op(name, *inputs, **args):
    result = "n" + str(len(nodes))
    nodes.append(h.make_node(name, inputs, [result], **args))
    return result

def weight(index, shape):
    name = "w" + str(index)
    data = archive.read("unet_epoch_406/data/" + str(index))
    array = np.frombuffer(data, "<f4").reshape(shape)
    if len(shape)==1:
        weights.append(nh.from_array(array,name))
        return name
    scale = np.maximum(np.abs(array).max(axis=(1,2,3)) / 127, 1e-10)
    q = np.rint(array / scale[:,None,None,None]).astype(np.int8)
    weights.append(nh.from_array(q, name))
    weights.append(nh.from_array(scale, name+"s"))
    weights.append(nh.from_array(np.zeros(shape[0],np.int8), name+"z"))
    return op("DequantizeLinear", name,name+"s",name+"z",axis=0)

def conv(x, index, channels, out, k=3):
    w = weight(index, (out, channels, k, k))
    b = weight(index + 1, (out,))
    return op("Conv", x, w, b, pads=[k//2]*4)

def block(x, index, channels, out):
    x = op("Relu", conv(x, index, channels, out))
    return op("Relu", conv(x, index+2, out, out))

weights.append(nh.from_array(np.array([1,1,2,2], np.float32), "scales"))
skips = []
x, channels = "rgb", 3
for i, out in enumerate([64,128,256,512]):
    x = block(x, 4*i, channels, out)
    skips.append(x)
    channels = out
    x = op("MaxPool", x, kernel_shape=[2,2], strides=[2,2])
x = block(x, 16, 512, 1024)
for i, out in enumerate([512,256,128,64]):
    x = op("Resize", x, "", "scales", mode="nearest",
           coordinate_transformation_mode="asymmetric", nearest_mode="floor")
    x = block(op("Concat", x, skips.pop(), axis=1), 20+4*i, 3*out, out)
x = conv(x, 36, 64, 3, k=1)
def info(name):
    return h.make_tensor_value_info(name,T.FLOAT,[1,3,128,128])
graph = h.make_graph(nodes,"FODUU Watermark Removal",[info("rgb")],[info(x)],weights)
model = h.make_model(graph,opset_imports=[h.make_opsetid("",17)],ir_version=9)
onnx.checker.check_model(model)
onnx.save(model, sys.argv[2])
